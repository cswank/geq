"""The mount controller board: parts, nets and placement.

One source for both generators: gen_sch.py draws the schematic from it and
gen_pcb.py places the footprints, so the two can't drift apart.

Signals match the existing code:
  - Pi UART (GPIO14 TX through 1k, GPIO15 RX) is a single-wire bus shared
    by both TMC2209s (addresses 0 = RA, 1 = Dec) and the Pico (GP9, 0x11).
  - TMC2209 INDEX -> Pico GP15 (RA), GP13 (Dec).
  - Pico GP14 -> Pi GPIO23 (RA), GP12 -> Pi GPIO24 (Dec)   (controller/main.go)
  - Pi GPIO25 drives the drivers' ENN (pulled low = enabled by default).
  - Pi GPIO22 drives the Pico's RUN pin (10k pull-up), so the Pi can reset it
    by driving it low; leave it an input otherwise.

Placement: board coordinates in mm from the top-left corner, top side
unless side="B".  The board is 135 x 100; the Pi hangs under the right
half like a HAT (its 40-pin header is the socket on the bottom).
"""

from dataclasses import dataclass, field

R0603 = "Resistor_SMD:R_0603_1608Metric"
C0603 = "Capacitor_SMD:C_0603_1608Metric"
C1206 = "Capacitor_SMD:C_1206_3216Metric"
C1210 = "Capacitor_SMD:C_1210_3225Metric"
SOD123 = "Diode_SMD:D_SOD-123"

BOARD_W, BOARD_H = 135.0, 100.0
PI_CORNER = (70.0, 42.0)          # Pi's corner under the board (HAT geometry from KiCad's template)


@dataclass
class Part:
    ref: str
    lib_id: str
    value: str
    footprint: str
    pins: dict                    # pin number -> net name (None = no connect)
    sch: tuple                    # schematic position (mm)
    pcb: tuple = None             # (x, y, rotation) on the board; None = placed by gen_pcb
    side: str = "F"
    fields: dict = field(default_factory=dict)


def R(ref, value, a, b, sch, pcb=None, fp=R0603, **f):
    return Part(ref, "Device:R", value, fp, {"1": a, "2": b}, sch, pcb, fields=f)


def C(ref, value, a, b, sch, pcb=None, fp=C0603, **f):
    return Part(ref, "Device:C", value, fp, {"1": a, "2": b}, sch, pcb, fields=f)


def tmc2209(ref, name, addr_hi, sch, pcb):
    """Driver plus its own passives.  `name` prefixes local nets (RA/DEC)."""
    x, y = sch
    px, py = pcb
    n = lambda s: f"{name}_{s}"
    parts = [
        Part(ref, "Driver_Motor:TMC2209-LA", "TMC2209-LA",
             "Package_DFN_QFN:VQFN-28-1EP_5x5mm_P0.5mm_EP3.7x3.7mm",
             {"1": n("B2"), "2": "DRV_EN", "3": "GND", "4": n("CPO"), "5": n("CPI"),
              "6": n("VCP"), "7": "GND", "8": n("5VOUT"),
              "9": "+3V3" if addr_hi else "GND",     # MS1_AD0: UART address bit 0
              "10": "GND",                           # MS2_AD1
              "11": None, "12": n("INDEX"), "13": "GND", "14": "UART", "15": "+3V3",
              "16": "GND", "17": n("VREF"), "18": "GND", "19": "GND", "20": "GND",
              "21": n("A2"), "22": "VMOT", "23": n("BRA"), "24": n("A1"), "25": None,
              "26": n("B1"), "27": n("BRB"), "28": "VMOT", "29": "GND"},
             (x, y), (px, py, 0), fields={"MPN": "TMC2209-LA-T"}),
        # VQFN-28 pin sides (counter-clockwise from pin 1, top-left): left 1-7
        # (OB2..SPREAD), bottom 8-14 (5VOUT..PDN_UART), right 15-21 (VCC_IO..OA2),
        # top 22-28 (VS, BRA, OA1, NC, OB1, BRB, VS).  Passives sit by their pins.
        C(f"C{ref[1:]}1", "22n 50V", n("CPO"), n("CPI"), (x - 30, y - 15), (px - 5, py + 0.5, 90)),
        C(f"C{ref[1:]}2", "100n 50V", n("VCP"), "VMOT", (x - 22, y - 15), (px - 7.5, py + 1.5, 90)),
        C(f"C{ref[1:]}3", "2.2u 10V", n("5VOUT"), "GND", (x - 30, y + 15), (px - 5, py + 5.5, 0)),
        C(f"C{ref[1:]}4", "100n 50V", n("5VOUT"), "GND", (x - 22, y + 15), (px - 5, py + 7.5, 0)),
        C(f"C{ref[1:]}5", "100n 50V", "+3V3", "GND", (x + 30, y - 15), (px + 5, py + 3, 90)),
        C(f"C{ref[1:]}6", "100n 50V", "VMOT", "GND", (x + 22, y - 15), (px + 3.5, py - 5, 0)),
        C(f"C{ref[1:]}7", "100n 50V", "VMOT", "GND", (x + 38, y - 15), (px - 3.5, py - 5, 0)),
        # VREF from the internal 5 V: 1.35 V -> ~1 A RMS with 0.11 ohm sense.
        # UART current settings scale down from this.
        R(f"R{ref[1:]}1", "27k", n("5VOUT"), n("VREF"), (x - 38, y + 15), (px + 7.5, py + 0.5, 90)),
        R(f"R{ref[1:]}2", "10k", n("VREF"), "GND", (x - 46, y + 15), (px + 9.5, py + 0.5, 90)),
        R(f"R{ref[1:]}3", "0.11 1%", n("BRA"), "GND", (x + 30, y + 15),
          (px + 5, py - 9, 90), fp="Resistor_SMD:R_1206_3216Metric"),
        R(f"R{ref[1:]}4", "0.11 1%", n("BRB"), "GND", (x + 38, y + 15),
          (px - 5, py - 9, 90), fp="Resistor_SMD:R_1206_3216Metric"),
    ]
    return parts


def motor_jack(ref, name, sch, pcb):
    return Part(ref, "Connector_Generic:Conn_01x04", f"{name} motor",
                "Connector_JST:JST_XH_B4B-XH-A_1x04_P2.50mm_Vertical",
                {"1": f"{name}_A1", "2": f"{name}_A2", "3": f"{name}_B1", "4": f"{name}_B2"},
                sch, pcb)


PI_PINS = {str(i): None for i in range(1, 41)}
PI_PINS.update({
    "1": "+3V3", "17": "+3V3",                       # Pi's 3.3 V: driver logic, address strap
    "2": "+5V", "4": "+5V",                          # back-powers the Pi
    "8": "PI_TX",                                    # GPIO14 TXD
    "10": "UART",                                    # GPIO15 RXD, on the bus
    "15": "PICO_RUN",                                # GPIO22
    "16": "RA_SIG",                                  # GPIO23 (main.go raPin)
    "18": "DEC_SIG",                                 # GPIO24 (main.go decPin)
    "22": "DRV_EN",                                  # GPIO25
})
for g in (6, 9, 14, 20, 25, 30, 34, 39):
    PI_PINS[str(g)] = "GND"

PICO_PINS = {str(i): None for i in range(1, 41)}
PICO_PINS.update({
    "1": "PICO_TX",        # GP0, UART0 log output
    "2": "PICO_RX",        # GP1
    "12": "UART",          # GP9, UART1 RX: listens on the driver bus
    "16": "DEC_SIG",       # GP12
    "17": "DEC_INDEX",     # GP13
    "19": "RA_SIG",        # GP14
    "20": "RA_INDEX",      # GP15
    "30": "PICO_RUN",
    "36": "PICO_3V3",      # 3V3 out: RUN pull-up
    "39": "PICO_VSYS",
})
for g in (3, 8, 13, 18, 23, 28, 38):
    PICO_PINS[str(g)] = "GND"
# AGND (33) stays open: the ADC isn't used, and KiCad's symbol types it as a
# power output that would clash with GND in ERC.

PARTS = [
    # ------------------------------------------------------------ power in
    Part("J1", "Connector:Barrel_Jack", "12-24V 5.5/2.1",
         "Connector_BarrelJack:BarrelJack_CUI_PJ-102AH_Horizontal",
         {"1": "VIN_RAW", "2": "GND"}, (30, 40), (7, 79, 0), fields={"MPN": "CUI PJ-102AH"}),
    Part("J2", "Connector:Screw_Terminal_01x02", "12-24V",
         "TerminalBlock_Phoenix:TerminalBlock_Phoenix_MKDS-1,5-2-5.08_1x02_P5.08mm_Horizontal",
         {"1": "VIN_RAW", "2": "GND"}, (30, 60), (4.5, 60, 90)),
    Part("F1", "Device:Fuse", "5A mini blade", "Fuse:Fuseholder_Blade_Mini_Keystone_3568",
         {"1": "VIN_RAW", "2": "VIN_F"}, (55, 40), (30, 93, 0), fields={"MPN": "Keystone 3568"}),
    # reverse-polarity: P-FET, drain to the input, source to the load
    Part("Q1", "Transistor_FET:FDS9435A", "FDS9435A", "Package_SO:SOIC-8_3.9x4.9mm_P1.27mm",
         {"1": "VMOT", "2": "VMOT", "3": "VMOT", "4": "Q1_G",
          "5": "VIN_F", "6": "VIN_F", "7": "VIN_F", "8": "VIN_F"}, (80, 40), (28, 80, 0)),
    R("R1", "100k", "Q1_G", "GND", (95, 55), (21, 76, 90)),
    Part("D1", "Device:D_Zener", "12V", SOD123, {"1": "VMOT", "2": "Q1_G"}, (95, 30),
         (21, 81, 90), fields={"MPN": "BZT52C12"}),
    # surge clamp for hot-plugging a 24 V supply: the drivers are only good to
    # 29 V.  After the FET, so a reversed supply doesn't conduct through it.
    # A big one, because it clamps lower at the same current.
    Part("D4", "Device:D_Zener", "SMDJ24A", "Diode_SMD:D_SMC", {"1": "VMOT", "2": "GND"}, (115, 65),
         (29.5, 70, 90), fields={"MPN": "SMDJ24A"}),
    Part("C1", "Device:C_Polarized", "100u 35V", "Capacitor_SMD:CP_Elec_8x10.5",
         {"1": "VMOT", "2": "GND"}, (110, 40), (10, 44, 90)),
    Part("C2", "Device:C_Polarized", "100u 35V", "Capacitor_SMD:CP_Elec_8x10.5",
         {"1": "VMOT", "2": "GND"}, (120, 40), (42, 44, 90)),

    # ------------------------------------------------------------ 5 V, 4 A
    # LMR33640ADDA (400 kHz, adjustable).  Vout = 1.0 V * (1 + 100k/24.3k) = 5.12 V,
    # like the Pi's own 5.1 V supply: the run to the Pi header drops ~0.1 V at 3 A.
    Part("U1", "Regulator_Switching:LMR33640ADDA", "LMR33640ADDA",
         "Package_SO:Texas_HSOP-8-1EP_3.9x4.9mm_P1.27mm_ThermalVias",
         {"1": "GND", "2": "VMOT", "3": "VMOT", "4": None, "5": "BUCK_FB",   # EN (3) tied to VIN, as the datasheet allows
          "6": "BUCK_VCC", "7": "BUCK_BOOT", "8": "BUCK_SW", "9": "GND"},
         (170, 45), (44, 72, 0), fields={"MPN": "LMR33640ADDAR"}),
    C("C3", "10u 50V", "VMOT", "GND", (140, 50), (37, 75, 90), fp=C1210),
    C("C4", "10u 50V", "VMOT", "GND", (148, 50), (37, 80, 90), fp=C1210),
    # right against VIN (pin 2) and PGND (pin 1): the high-frequency input loop
    C("C5", "100n 50V", "VMOT", "GND", (156, 50), (39.2, 70.72, 90)),
    C("C6", "100n 50V", "BUCK_BOOT", "BUCK_SW", (190, 30), (48, 66, 0)),
    C("C7", "1u 16V", "BUCK_VCC", "GND", (190, 60), (48, 78, 0)),
    Part("L1", "Device:L", "6.8u", "Inductor_SMD:L_Bourns_SRP1038C_10.0x10.0mm",
         {"1": "BUCK_SW", "2": "+5V"}, (205, 40), (57, 70, 0), fields={"MPN": "SRP1038CC-6R8M"}),
    R("R3", "100k", "+5V", "BUCK_FB", (215, 60), (48, 81.5, 0)),
    R("R4", "24.3k", "BUCK_FB", "GND", (223, 60), (48, 84, 0)),
    C("C8", "22u 16V", "+5V", "GND", (230, 45), (55, 79, 0), fp=C1206),
    C("C9", "22u 16V", "+5V", "GND", (238, 45), (55, 83, 0), fp=C1206),
    C("C10", "22u 16V", "+5V", "GND", (246, 45), (60, 79, 0), fp=C1206),
    C("C11", "22u 16V", "+5V", "GND", (254, 45), (60, 83, 0), fp=C1206),
    R("R5", "1k", "+5V", "LED_A", (240, 75), (55, 92, 0)),
    Part("D2", "Device:LED", "green", "LED_SMD:LED_0603_1608Metric",
         {"1": "GND", "2": "LED_A"}, (250, 75), (60, 92, 0)),

    # ------------------------------------------------------------ drivers
    *tmc2209("U2", "RA", False, (70, 140), (16, 22)),
    *tmc2209("U3", "DEC", True, (180, 140), (46, 22)),
    motor_jack("J3", "RA", (110, 190), (16, 5, 0)),
    motor_jack("J4", "DEC", (220, 190), (46, 5, 0)),

    # ------------------------------------------------------------ Pi + Pico
    Part("J5", "Connector_Generic:Conn_02x20_Odd_Even", "Raspberry Pi",
         "Connector_PinSocket_2.54mm:PinSocket_2x20_P2.54mm_Vertical",
         PI_PINS, (320, 70), None, side="B"),
    Part("U4", "MCU_Module:RaspberryPi_Pico", "Pico", "Module:RaspberryPi_Pico_Common_THT",
         PICO_PINS, (330, 190), (101, 20, 270)),
    Part("D3", "Device:D_Schottky", "B5819W", SOD123, {"1": "PICO_VSYS", "2": "+5V"},
         (280, 230), (78, 36, 0), fields={"MPN": "B5819W"}),
    R("R6", "1k", "PI_TX", "UART", (280, 120), (86, 36, 0)),
    R("R7", "10k", "DRV_EN", "GND", (290, 120), (92, 36, 0)),
    # RUN's own ~50k pull-up against the Pi GPIO's default ~50k pull-down
    # would sit mid-rail; this holds the Pico running until the Pi drives it low.
    R("R8", "10k", "PICO_RUN", "PICO_3V3", (300, 120), (98, 36, 0)),
    Part("J6", "Connector_Generic:Conn_01x03", "Pico UART",
         "Connector_PinHeader_2.54mm:PinHeader_1x03_P2.54mm_Vertical",
         {"1": "GND", "2": "PICO_TX", "3": "PICO_RX"}, (380, 230), (118, 4.5, 90))   # next to GP0/GP1,
]

# Power-entry nets ERC needs told are driven.
PWR_FLAGS = ["VIN_RAW", "VMOT", "+5V", "+3V3", "PICO_VSYS"]   # GND is driven by the Pico symbol

# M3 holes for the enclosure; the Pi's M2.5 holes come with its footprint group.
MOUNT_HOLES = [(4, 4), (131, 4), (4, 96), (64, 96)]
PI_HOLES = [(3.5, 3.5), (61.5, 3.5), (3.5, 52.5), (61.5, 52.5),   # Pi 4/5 (HAT)
            (3.5, 26.5), (61.5, 26.5)]                            # Pi Zero 2 W

# Track widths (mm) by net; everything else gets the default 0.25.
POWER_NETS = {"VMOT": 1.0, "VIN_RAW": 1.2, "VIN_F": 1.2, "+5V": 1.0, "GND": 0.8, "BUCK_SW": 1.0,
              **{f"{m}_{c}": 0.8 for m in ("RA", "DEC") for c in ("A1", "A2", "B1", "B2", "BRA", "BRB")}}
