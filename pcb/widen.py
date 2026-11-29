"""Undo Freerouting's neck-downs where there's room.

Freerouting narrows traces (to 0.15 mm here) to slip between fine-pitch pins,
and often leaves a whole run narrow.  Widen every track to its net class
width, then let DRC say which ones now crowd something and step those back
down, until DRC is clean.

  python3 widen.py
"""

import json
import subprocess

import pcbnew

import design

LADDER = [1.2, 1.0, 0.8, 0.6, 0.5, 0.4, 0.3, 0.25, 0.2]
CROWDED = {"clearance", "shorting_items", "hole_clearance", "copper_edge_clearance", "solder_mask_bridge"}


def drc(path):
    subprocess.run(["kicad-cli", "pcb", "drc", "--refill-zones", "--save-board", "--format", "json",
                    "-o", "drc.json", path], check=True, capture_output=True)
    return json.load(open("drc.json"))


def split(board, t, piece=2.0):
    """Cut a straight track into ~2 mm pieces so each can be widened on its own."""
    n = int(pcbnew.ToMM(t.GetLength()) // piece)
    if n < 2:
        return
    s, e = t.GetStart(), t.GetEnd()
    pts = [pcbnew.VECTOR2I(int(s.x + (e.x - s.x) * i / n), int(s.y + (e.y - s.y) * i / n)) for i in range(n + 1)]
    for a, b in zip(pts, pts[1:]):
        seg = pcbnew.PCB_TRACK(board)
        seg.SetStart(a); seg.SetEnd(b)
        seg.SetWidth(t.GetWidth()); seg.SetLayer(t.GetLayer()); seg.SetNet(t.GetNet())
        board.Add(seg)
    board.Remove(t)


def main(path="geq.kicad_pcb"):
    board = pcbnew.LoadBoard(path)
    target = lambda t: design.POWER_NETS.get(t.GetNetname().lstrip("/"), 0.25)   # = the net classes
    narrow = lambda t: t.GetClass() == "PCB_TRACK" and pcbnew.ToMM(t.GetWidth()) < target(t) - 1e-3
    for t in [t for t in board.GetTracks() if narrow(t)]:
        split(board, t)
    want = {}
    for t in board.GetTracks():
        if narrow(t):
            orig = pcbnew.ToMM(t.GetWidth())
            want[t.m_Uuid.AsString()] = [w for w in LADDER if orig < w <= target(t) + 1e-3] + [orig]
            t.SetWidth(pcbnew.FromMM(target(t)))
    pcbnew.SaveBoard(path, board)
    print(f"widened {len(want)} tracks")

    for rnd in range(20):
        d = drc(path)
        crowded = {i["uuid"] for v in d["violations"] if v["type"] in CROWDED for i in v["items"]} & set(want)
        if not crowded:
            break
        board = pcbnew.LoadBoard(path)
        for t in board.GetTracks():
            u = t.m_Uuid.AsString()
            if u in crowded:
                cur = pcbnew.ToMM(t.GetWidth())
                lower = [w for w in want[u] if w < cur - 1e-3]
                if lower:
                    t.SetWidth(pcbnew.FromMM(lower[0]))
        pcbnew.SaveBoard(path, board)
        print(f"round {rnd + 1}: stepped down {len(crowded)} tracks")


if __name__ == "__main__":
    main()
