"""Autoroute geq.kicad_pcb with Freerouting, then pour ground and VMOT and
stitch the Pi's 5 V feed.

  python3 gen_pcb.py && python3 route.py [passes]
  python3 route.py --pours-only      redo the pours on the routed board
"""

import math
import os
import subprocess
import sys

import pcbnew

import gen_pcb

PASSES = next((a for a in sys.argv[1:] if a.isdigit()), "40")


# VMOT pours (board mm, priority over ground): the reverse-polarity FET's
# source pins out to the input caps and the 5 V converter carry the whole
# board's current, and the drivers' supply pins sit between fine-pitch pins
# where the router could only reach with narrow traces.
VMOT_POURS = [
    (pcbnew.F_Cu, [(24, 71), (40, 71), (40, 84), (24, 84)]),     # Q1 source -> C3/C4/C5 -> U1 (clear of C5's GND pad)
    # a strip along the drivers' supply pins, fed by a corridor up from C2; the
    # rest of the bottom under the drivers is ground, to spread their heat
    (pcbnew.B_Cu, [(2, 12), (64, 12), (64, 20.2), (44.3, 20.2), (44.3, 27), (47, 29), (47, 50),
                   (37, 50), (37, 38), (39.2, 36), (39.2, 20.2), (2, 20.2)]),
]


def zone(board, net, layer, pts, priority=0):
    z = pcbnew.ZONE(board)
    outline = z.Outline()
    outline.NewOutline()
    for x, y in pts:
        outline.Append(gen_pcb.mm(x, y))
    layers = pcbnew.LSET()
    layers.AddLayer(layer)
    z.SetLayerSet(layers)                # SetLayer() doesn't take on zones
    z.SetNet(board.FindNet(net))
    z.SetAssignedPriority(priority)
    z.SetLocalClearance(pcbnew.FromMM(0.3))
    z.SetMinThickness(pcbnew.FromMM(0.25))
    # solid: thermal spokes can't reach the QFN/HSOP pins
    z.SetPadConnection(pcbnew.ZONE_CONNECTION_FULL)
    board.Add(z)


def pi_feed(board, ref="L1", pad_num="2", offset=0.9):
    """The Pi's 5 V leaves L1's output pad through one via to the bottom
    layer; one 0.4 mm via is marginal at 3-4 A.  Add four around it, and a
    pad-sized patch on the bottom that ties them to the trace."""
    pad = next(p for p in board.FindFootprintByReference(ref).Pads() if p.GetNumber() == pad_num)
    c, net = pad.GetPosition(), pad.GetNet()
    have = {(v.GetPosition().x, v.GetPosition().y) for v in board.GetTracks() if v.GetClass() == "PCB_VIA"}
    for dx in (-offset, offset):
        for dy in (-offset, offset):
            at = pcbnew.VECTOR2I(c.x + pcbnew.FromMM(dx), c.y + pcbnew.FromMM(dy))
            if (at.x, at.y) in have:
                continue
            v = pcbnew.PCB_VIA(board)
            v.SetPosition(at)
            v.SetDrill(pcbnew.FromMM(0.4)); v.SetWidth(pcbnew.FromMM(0.8))
            v.SetNet(net)
            board.Add(v)
    bb = pad.GetBoundingBox()
    x0, y0 = pcbnew.ToMM(bb.GetLeft()) - gen_pcb.ORIGIN[0], pcbnew.ToMM(bb.GetTop()) - gen_pcb.ORIGIN[1]
    x1, y1 = pcbnew.ToMM(bb.GetRight()) - gen_pcb.ORIGIN[0], pcbnew.ToMM(bb.GetBottom()) - gen_pcb.ORIGIN[1]
    zone(board, net.GetNetname(), pcbnew.B_Cu, [(x0, y0), (x1, y0), (x1, y1), (x0, y1)], priority=2)


# Ground stitching: (x0, y0, x1, y1, pitch), board mm.  Close together around
# the drivers and the 5 V converter, sparse elsewhere.
STITCH = [
    (3, 9, 63, 45, 5),
    (33, 62, 65, 90, 5),
    (3, 3, 132, 97, 15),
]


def stitch(board, drill=0.3, dia=0.6, apart=3.0):
    """Tie the two ground pours together wherever both are solid around a grid
    point and there's no pad.  Needs the zones filled; running it again adds
    nothing."""
    fills = [[z.GetFilledPolysList(layer) for z in board.Zones() if z.GetNetname() == "/GND" and z.IsOnLayer(layer)]
             for layer in (pcbnew.F_Cu, pcbnew.B_Cu)]
    pads = [p for fp in board.GetFootprints() for p in fp.Pads()]
    have = [v.GetPosition() for v in board.GetTracks() if v.GetClass() == "PCB_VIA" and v.GetNetname() == "/GND"]
    reach = pcbnew.FromMM(dia / 2 + 0.1)
    around = [(0, 0)] + [(reach * math.cos(k * math.pi / 8), reach * math.sin(k * math.pi / 8)) for k in range(16)]
    added = 0
    for x0, y0, x1, y1, pitch in STITCH:
        for i in range(int((x1 - x0) / pitch) + 1):
            for j in range(int((y1 - y0) / pitch) + 1):
                at = gen_pcb.mm(x0 + i * pitch, y0 + j * pitch)
                ring = [pcbnew.VECTOR2I(int(at.x + dx), int(at.y + dy)) for dx, dy in around]
                if any(math.hypot(at.x - h.x, at.y - h.y) < pcbnew.FromMM(apart) for h in have):
                    continue
                if not all(any(f.Contains(p) for f in layer) for layer in fills for p in ring):
                    continue
                if any(p.HitTest(at, pcbnew.FromMM(dia / 2 + 0.2)) for p in pads):
                    continue
                v = pcbnew.PCB_VIA(board)
                v.SetPosition(at)
                v.SetDrill(pcbnew.FromMM(drill)); v.SetWidth(pcbnew.FromMM(dia))
                v.SetNet(board.FindNet("/GND"))
                board.Add(v)
                have.append(at)
                added += 1
    print(f"ground stitching: {added} vias added")


def pours(board):
    for z in list(board.Zones()):
        board.Delete(z)
    w, h = gen_pcb.design.BOARD_W, gen_pcb.design.BOARD_H
    for layer in (pcbnew.F_Cu, pcbnew.B_Cu):
        zone(board, "/GND", layer, [(0, 0), (w, 0), (w, h), (0, h)])
    for layer, pts in VMOT_POURS:
        zone(board, "/VMOT", layer, pts, priority=1)
    pi_feed(board)
    pcbnew.ZONE_FILLER(board).Fill(board.Zones())
    stitch(board)
    pcbnew.ZONE_FILLER(board).Fill(board.Zones())


def main():
    board = pcbnew.LoadBoard("geq.kicad_pcb")
    if "--pours-only" in sys.argv:
        pours(board)
        pcbnew.SaveBoard("geq.kicad_pcb", board)
        return
    if not pcbnew.ExportSpecctraDSN(board, "geq.dsn"):
        raise SystemExit("DSN export failed")
    # Freerouting necks traces down to fit 0.5 mm-pitch pins; keep the necks at
    # 0.25 mm (it otherwise goes to 0.15).  widen.py then fattens what it can.
    env = dict(os.environ, FREEROUTING__ROUTER__NECK_WIDTH_UM="250")
    subprocess.run(["freerouting", "-de", "geq.dsn", "-do", "geq.ses", "-mp", PASSES], check=True, env=env)
    if not pcbnew.ImportSpecctraSES(board, "geq.ses"):
        raise SystemExit("SES import failed")
    pours(board)
    pcbnew.SaveBoard("geq.kicad_pcb", board)
    print(f"tracks: {len(board.GetTracks())}")


if __name__ == "__main__":
    main()
