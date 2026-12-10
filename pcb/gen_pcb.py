"""Write geq.kicad_pcb (placed, unrouted) and geq.kicad_pro from design.py.

route.py then autoroutes it with Freerouting and pours the ground planes.
"""

import json
import os

import pcbnew

import check_netlist
import design
import gen_sch

ORIGIN = (50.0, 50.0)                 # board's top-left corner on the KiCad page
FP_DIR = os.environ["KICAD10_FOOTPRINT_DIR"]
TEMPLATE = os.path.join(os.environ["KICAD10_TEMPLATE_DIR"], "RaspberryPi-HAT", "RaspberryPi-HAT.kicad_pcb")
TEMPLATE_PI_CORNER = (100.0, 44.0)    # the template's Pi corner (holes sit 3.5 mm in)


def mm(x, y):
    return pcbnew.VECTOR2I_MM(ORIGIN[0] + x, ORIGIN[1] + y)


def load_fp(fpid):
    lib, name = fpid.split(":")
    fp = pcbnew.FootprintLoad(os.path.join(FP_DIR, lib + ".pretty"), name)
    if fp is None:
        raise SystemExit(f"footprint not found: {fpid}")
    fp.SetFPID(pcbnew.LIB_ID(lib, name))
    return fp


def courtyard(fp):
    layer = pcbnew.B_CrtYd if fp.IsFlipped() else pcbnew.F_CrtYd
    box = fp.GetCourtyard(layer).BBox()
    return box if box.GetWidth() > 0 else fp.GetBoundingBox(False)


def thermal_vias(board, fp, pad_num, net, n=3, pitch=1.2):
    """0.3 mm vias under an exposed pad (the stock thermal-via footprints use 0.2 mm)."""
    pad = next(p for p in fp.Pads() if p.GetNumber() == pad_num)
    c = pad.GetPosition()
    for i in range(n):
        for j in range(n):
            v = pcbnew.PCB_VIA(board)
            v.SetPosition(pcbnew.VECTOR2I(c.x + pcbnew.FromMM((i - (n - 1) / 2) * pitch),
                                          c.y + pcbnew.FromMM((j - (n - 1) / 2) * pitch)))
            v.SetDrill(pcbnew.FromMM(0.3)); v.SetWidth(pcbnew.FromMM(0.6))
            v.SetNet(net)
            board.Add(v)


def add_fp(board, ref, value, fpid, nets, at=None, rot=0, side="F", fields=None, center=True):
    fp = load_fp(fpid)
    board.Add(fp)                     # before Flip, which needs the board's layers
    fp.SetReference(ref)
    fp.SetValue(value)
    fp.SetPath(pcbnew.KIID_PATH(f"/{gen_sch.symbol_uuid(ref)}"))
    for k, v in (fields or {}).items():
        fp.SetField(k, v)
        fp.GetField(k).SetVisible(False)      # MPNs belong in the BOM, not on the silk
    if at:
        fp.SetPosition(mm(*at))
    if side == "B":
        fp.Flip(fp.GetPosition(), pcbnew.FLIP_DIRECTION_TOP_BOTTOM)
    fp.SetOrientationDegrees(rot)
    if at and center:
        # design.py positions are body centers; many footprints have their origin at pin 1
        c = courtyard(fp).Centre()
        fp.Move(pcbnew.VECTOR2I(mm(*at).x - c.x, mm(*at).y - c.y))
    for pad in fp.Pads():
        net = nets.get(pad.GetNumber())
        if net:
            pad.SetNet(net)
    return fp


def place_pi_socket(board, part, nets):
    """Copy the HAT template's socket placement, offset to our Pi corner."""
    tmpl = pcbnew.LoadBoard(TEMPLATE)
    tsock = next(f for f in tmpl.GetFootprints() if f.GetFPIDAsString().endswith("PinSocket_2x20_P2.54mm_Vertical"))
    dx = design.PI_CORNER[0] + ORIGIN[0] - TEMPLATE_PI_CORNER[0]
    dy = design.PI_CORNER[1] + ORIGIN[1] - TEMPLATE_PI_CORNER[1]
    want = {p.GetNumber(): (pcbnew.ToMM(p.GetPosition().x) + dx, pcbnew.ToMM(p.GetPosition().y) + dy)
            for p in tsock.Pads()}
    tpos = tsock.GetPosition()
    fp = add_fp(board, part.ref, part.value, part.footprint, nets,
                at=(pcbnew.ToMM(tpos.x) + dx - ORIGIN[0], pcbnew.ToMM(tpos.y) + dy - ORIGIN[1]),
                rot=tsock.GetOrientationDegrees(), side="B", center=False)
    for p in fp.Pads():
        x, y = pcbnew.ToMM(p.GetPosition().x), pcbnew.ToMM(p.GetPosition().y)
        wx, wy = want[p.GetNumber()]
        if abs(x - wx) > 0.01 or abs(y - wy) > 0.01:
            raise SystemExit(f"Pi socket pad {p.GetNumber()} at ({x:.2f},{y:.2f}), template says ({wx:.2f},{wy:.2f})")
    return fp


def outline(board, w, h, r=3.0):
    def seg(a, b):
        s = pcbnew.PCB_SHAPE(board, pcbnew.SHAPE_T_SEGMENT)
        s.SetStart(mm(*a)); s.SetEnd(mm(*b))
        s.SetLayer(pcbnew.Edge_Cuts); s.SetWidth(pcbnew.FromMM(0.1))
        board.Add(s)

    def arc(c, start, end):
        s = pcbnew.PCB_SHAPE(board, pcbnew.SHAPE_T_ARC)
        s.SetCenter(mm(*c)); s.SetStart(mm(*start)); s.SetEnd(mm(*end))
        s.SetLayer(pcbnew.Edge_Cuts); s.SetWidth(pcbnew.FromMM(0.1))
        board.Add(s)

    seg((r, 0), (w - r, 0)); seg((w, r), (w, h - r)); seg((w - r, h), (r, h)); seg((0, h - r), (0, r))
    arc((w - r, r), (w - r, 0), (w, r))
    arc((w - r, h - r), (w, h - r), (w - r, h))
    arc((r, h - r), (r, h), (0, h - r))
    arc((r, r), (0, r), (r, 0))


def text(board, s, x, y, size=1.2, layer=pcbnew.F_SilkS):
    t = pcbnew.PCB_TEXT(board)
    t.SetText(s); t.SetPosition(mm(x, y)); t.SetLayer(layer)
    t.SetTextSize(pcbnew.VECTOR2I_MM(size, size)); t.SetTextThickness(pcbnew.FromMM(size * 0.15))
    if layer == pcbnew.B_SilkS:
        t.SetMirrored(True)
    board.Add(t)


def project_file():
    classes = [{"name": "Default", "track_width": 0.25, "clearance": 0.2, "via_diameter": 0.6,
                "via_drill": 0.3, "microvia_diameter": 0.3, "microvia_drill": 0.1,
                "diff_pair_width": 0.2, "diff_pair_gap": 0.25, "wire_width": 6, "bus_width": 12,
                "line_style": 0, "pcb_color": "rgba(0, 0, 0, 0.000)", "schematic_color": "rgba(0, 0, 0, 0.000)",
                "priority": 2147483647}]
    patterns = []
    widths = sorted(set(design.POWER_NETS.values()))
    for i, w in enumerate(widths):
        name = f"Power_{w:g}mm"
        classes.append({**classes[0], "name": name, "track_width": w, "via_diameter": 0.8,
                        "via_drill": 0.4, "priority": i})
        patterns += [{"netclass": name, "pattern": "/" + n} for n, nw in design.POWER_NETS.items() if nw == w]
    pro = {"meta": {"filename": "geq.kicad_pro", "version": 3},
           "net_settings": {"classes": classes, "meta": {"version": 4}, "netclass_patterns": patterns},
           "board": {"design_settings": {"rules": {"min_clearance": 0.2, "min_track_width": 0.25,
                                                   "min_via_diameter": 0.5, "min_through_hole_diameter": 0.3,
                                                   "min_copper_edge_clearance": 0.3}}},
           "schematic": {}, "pcbnew": {}, "sheets": [], "text_variables": {}}
    with open("geq.kicad_pro", "w") as f:
        json.dump(pro, f, indent=2)


def main():
    project_file()
    board = pcbnew.CreateEmptyBoard()
    board.SetCopperLayerCount(2)

    # Net names come from KiCad's own netlist of the schematic (gen_sch.py, then
    # `kicad-cli sch export netlist`), so the board matches it exactly, including
    # the "unconnected-..." nets that keep the router off unused pads.
    pin_nets = check_netlist.kicad_nets("geq.net", raw=True)
    nets = {}
    for n in sorted(set(pin_nets.values())):
        ni = pcbnew.NETINFO_ITEM(board, n)
        board.Add(ni)
        nets[n] = ni

    for p in design.PARTS:
        pn = {num: nets[pin_nets[(p.ref, num)]] for num in p.pins if (p.ref, num) in pin_nets}
        if p.ref == "J5":
            place_pi_socket(board, p, pn)
        else:
            x, y, rot = p.pcb
            fp = add_fp(board, p.ref, p.value, p.footprint, pn, at=(x, y), rot=rot, side=p.side, fields=p.fields)
            if p.lib_id == "Driver_Motor:TMC2209-LA":
                thermal_vias(board, fp, "29", nets["/GND"])

    i = 0
    for x, y in design.MOUNT_HOLES:
        i += 1
        add_fp(board, f"H{i}", "MountingHole", "MountingHole:MountingHole_3.2mm_M3", {}, at=(x, y))
    for hx, hy in design.PI_HOLES:
        i += 1
        add_fp(board, f"H{i}", "MountingHole", "MountingHole:MountingHole_2.7mm_M2.5", {},
               at=(design.PI_CORNER[0] + hx, design.PI_CORNER[1] + hy))

    outline(board, design.BOARD_W, design.BOARD_H)
    for s, x, y in [("RA", 16, 11), ("DEC", 46, 11), ("A1 A2 B1 B2", 31, 1.8), ("12-24V", 9, 53), ("FUSE 5A", 30, 87.5), ("Pico UART", 104, 3.5),
                    ("GEQ mount controller", 113, 38.5)]:
        text(board, s, x, y)
    text(board, "Raspberry Pi 5 / Zero 2 W", 100, 70, layer=pcbnew.B_SilkS)

    pcbnew.SaveBoard("geq.kicad_pcb", board)
    print(f"placed {len(board.GetFootprints())} footprints on {len(nets)} nets")


if __name__ == "__main__":
    main()
