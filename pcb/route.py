"""Autoroute geq.kicad_pcb with Freerouting, then pour ground and VMOT.

  python3 gen_pcb.py && python3 route.py [passes]
  python3 route.py --pours-only      redo the pours on the routed board
"""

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
    (pcbnew.B_Cu, [(2, 12), (64, 12), (64, 50), (2, 50)]),       # under both drivers and C1/C2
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


def pours(board):
    for z in list(board.Zones()):
        board.Delete(z)
    w, h = gen_pcb.design.BOARD_W, gen_pcb.design.BOARD_H
    for layer in (pcbnew.F_Cu, pcbnew.B_Cu):
        zone(board, "/GND", layer, [(0, 0), (w, 0), (w, h), (0, h)])
    for layer, pts in VMOT_POURS:
        zone(board, "/VMOT", layer, pts, priority=1)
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
