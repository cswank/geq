"""JLCPCB assembly files from KiCad's BOM and placement exports.

Reads fab/geq-bom.csv and fab/geq-pos.csv (from `make fab`) and writes
  fab/geq-jlc-bom.csv   Comment, Designator, Footprint, LCSC Part #
  fab/geq-jlc-cpl.csv   Designator, Mid X, Mid Y, Layer, Rotation
  fab/geq-hand.csv      what JLCPCB doesn't place: solder these yourself

LCSC numbers were picked from JLCPCB's catalog in December 2026, basic
parts where one fits (no per-part setup fee).  Stock changes: the BOM
upload flags anything short, and offers substitutes.
"""

import csv
import re

# (value, footprint) -> LCSC part, as grouped in KiCad's BOM
LCSC = {
    ("100n 50V", "Capacitor_SMD:C_0603_1608Metric"): "C14663",      # CC0603KRX7R9BB104, basic
    ("1u 16V", "Capacitor_SMD:C_0603_1608Metric"): "C15849",        # CL10A105KB8NNNC 50 V, basic
    ("22n 50V", "Capacitor_SMD:C_0603_1608Metric"): "C21122",       # CL10B223KB8NNNC, basic
    ("2.2u 10V", "Capacitor_SMD:C_0603_1608Metric"): "C23630",      # CL10A225KO8NNNC 16 V, basic
    ("22u 16V", "Capacitor_SMD:C_1206_3216Metric"): "C12891",       # CL31A226KAHNNNE 25 V, basic
    ("10u 50V", "Capacitor_SMD:C_1210_3225Metric"): "C412253",      # GRM32ER61H106KA12L
    ("100k", "Resistor_SMD:R_0603_1608Metric"): "C25803",           # 0603WAF1003T5E, basic
    ("24.3k", "Resistor_SMD:R_0603_1608Metric"): "C23348",           # 0603WAF2432T5E
    ("1k", "Resistor_SMD:R_0603_1608Metric"): "C21190",             # 0603WAF1001T5E, basic
    ("10k", "Resistor_SMD:R_0603_1608Metric"): "C25804",            # 0603WAF1002T5E, basic
    ("27k", "Resistor_SMD:R_0603_1608Metric"): "C22967",            # 0603WAF2702T5E, basic
    ("0.11 1%", "Resistor_SMD:R_1206_3216Metric"): "C22464898",     # RLH12FTCR110, 1 W sense
    ("12V", "Diode_SMD:D_SOD-123"): "C19077410",                    # BZT52C12
    ("SMDJ24A", "Diode_SMD:D_SMC"): "C362107",                      # SMDJ24A, 3 kW TVS
    ("B5819W", "Diode_SMD:D_SOD-123"): "C8598",                     # B5819W SL, basic
    ("green", "LED_SMD:LED_0603_1608Metric"): "C12624",             # KT-0603G
    ("FDS9435A", "Package_SO:SOIC-8_3.9x4.9mm_P1.27mm"): "C87670",  # onsemi FDS9435A
    ("LMR33640ADDA", "Package_SO:Texas_HSOP-8-1EP_3.9x4.9mm_P1.27mm_ThermalVias"): "C2836966",
    ("TMC2209-LA", "Package_DFN_QFN:VQFN-28-1EP_5x5mm_P0.5mm_EP3.7x3.7mm"): "C2150710",
}

# Big SMD parts not found at LCSC: easy to hand-solder (large pads), so
# they go with the through-hole parts.  Order these by MPN.
HAND_MPN = {
    ("100u 35V", "Capacitor_SMD:CP_Elec_8x10.5"): "Panasonic EEE-FK1V101P (100 µF 35 V, 8 × 10.2)",
    ("6.8u", "Inductor_SMD:L_Bourns_SRP1038C_10.0x10.0mm"): "Bourns SRP1038CC-6R8M",
    ("12-24V", "TerminalBlock_Phoenix:TerminalBlock_Phoenix_MKDS-1,5-2-5.08_1x02_P5.08mm_Horizontal"):
        "Phoenix Contact 1715721 (MKDS 1,5/2-5,08)",
    ("RA motor", "Connector_JST:JST_XH_B4B-XH-A_1x04_P2.50mm_Vertical"): "JST B4B-XH-A",
    ("DEC motor", "Connector_JST:JST_XH_B4B-XH-A_1x04_P2.50mm_Vertical"): "JST B4B-XH-A",
    ("Raspberry Pi", "Connector_PinSocket_2.54mm:PinSocket_2x20_P2.54mm_Vertical"):
        "2x20 female header, 2.54 mm (on the bottom; a stacking extension if the Pi 5 has its cooler)",
    ("Pico UART", "Connector_PinHeader_2.54mm:PinHeader_1x03_P2.54mm_Vertical"): "1x3 male header, 2.54 mm",
    ("Pico", "Module:RaspberryPi_Pico_Common_THT"): "Raspberry Pi Pico (soldered, or on 2x20 sockets)",
}

# JLCPCB's zero orientation differs from KiCad's for some packages.
# Checked in JLCPCB's placement preview (December 2026): the SOIC MOSFET
# and the VQFN drivers need 270; the LMR33640's HSOP model (C2836966)
# already matches KiCad's.  Check pin 1 of every polarized part in the
# preview before paying.
ROTATE = [
    (r"^SOIC-", 270),
    (r"^VQFN-", 270),
]


def rotation(package, rot):
    for pat, off in ROTATE:
        if re.search(pat, package):
            return (rot + off) % 360
    return rot % 360


def expand(refs):
    """'C24-C27,C32' -> ['C24', 'C25', 'C26', 'C27', 'C32']"""
    out = []
    for r in refs.split(","):
        m = re.fullmatch(r"([A-Z]+)(\d+)-[A-Z]+(\d+)", r.strip())
        if m:
            out += [f"{m[1]}{i}" for i in range(int(m[2]), int(m[3]) + 1)]
        else:
            out.append(r.strip())
    return out


def main():
    bom = list(csv.DictReader(open("fab/geq-bom.csv")))
    pos = {row["Ref"]: row for row in csv.DictReader(open("fab/geq-pos.csv"))}

    placed = set()
    with open("fab/geq-jlc-bom.csv", "w", newline="") as f, open("fab/geq-hand.csv", "w", newline="") as h:
        w = csv.writer(f)
        w.writerow(["Comment", "Designator", "Footprint", "LCSC Part #"])
        hw = csv.writer(h)
        hw.writerow(["Designator", "Value", "Footprint", "MPN", "Qty"])
        for row in bom:
            key = (row["Value"], row["Footprint"])
            refs = expand(row["Reference"])
            if key in LCSC:
                w.writerow([row["Value"], ",".join(refs), row["Footprint"].split(":")[1], LCSC[key]])
                placed.update(refs)
            else:
                hw.writerow([",".join(refs), row["Value"], row["Footprint"].split(":")[1],
                             HAND_MPN.get(key, row["MPN"]), len(refs)])

    with open("fab/geq-jlc-cpl.csv", "w", newline="") as f:
        w = csv.writer(f)
        w.writerow(["Designator", "Mid X", "Mid Y", "Layer", "Rotation"])
        for ref in sorted(placed, key=lambda r: (re.sub(r"\d", "", r), int(re.sub(r"\D", "", r)))):
            p = pos[ref]
            w.writerow([ref, f"{float(p['PosX']):.4f}mm", f"{float(p['PosY']):.4f}mm",
                        "Top" if p["Side"] == "top" else "Bottom", f"{rotation(p['Package'], float(p['Rot'])):g}"])

    todo = [v for v in LCSC.values() if not re.fullmatch(r"C\d+", v)]
    if todo:
        print(f"WARNING: no LCSC number yet for {todo}: look it up before uploading the BOM")
    missing = [k for k in LCSC if not any((r["Value"], r["Footprint"]) == k for r in bom)]
    if missing:
        raise SystemExit(f"LCSC table entries not in the BOM: {missing}")
    print(f"JLC: {len(placed)} parts placed; hand-solder list in fab/geq-hand.csv")


if __name__ == "__main__":
    main()
