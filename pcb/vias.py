"""Move Freerouting's vias out of SMD pads.

A via in a reflowed pad drains its solder down the hole.  Move each one just
off the pad along one of its own tracks (or a compass direction), join it
back with a short stub on the pad's layer, and let DRC say which moves crowd
something; those try the next direction, until DRC is clean.  A via with no
clean direction is deleted if the pad reaches its net without it.

Thermal pads and L1's output pad keep their vias on purpose.

  python3 vias.py
"""

import math

import pcbnew

import design
from widen import CROWDED, drc

KEEP = {("U1", "9"), ("U2", "29"), ("U3", "29"), ("L1", "2"), ("U1", "")}
GAP = 0.1                     # via edge to pad edge, mm


def in_pad(board, via):
    for fp in board.GetFootprints():
        for p in fp.Pads():
            if p.GetAttribute() == pcbnew.PAD_ATTRIB_SMD and (fp.GetReference(), p.GetNumber()) not in KEEP \
                    and p.GetNet().GetNetCode() == via.GetNet().GetNetCode() and p.HitTest(via.GetPosition(), 0):
                return p
    return None


def same(a, b):
    return a.x == b.x and a.y == b.y


def width(net):
    return design.POWER_NETS.get(net.lstrip("/"), 0.25)


def candidates(board, via, pad):
    """(direction, distance) pairs: along the via's own tracks first."""
    p = via.GetPosition()
    dirs = []
    for t in board.GetTracks():
        if t.GetClass() == "PCB_TRACK" and t.GetNetCode() == via.GetNetCode():
            for a, b in ((t.GetStart(), t.GetEnd()), (t.GetEnd(), t.GetStart())):
                if same(a, p) and not same(b, p):
                    dirs.append((b.x - a.x, b.y - a.y))
    dirs += [(math.cos(k * math.pi / 8), math.sin(k * math.pi / 8)) for k in range(16)]
    bb = pad.GetBoundingBox()
    out = []
    for dx, dy in dirs:
        n = math.hypot(dx, dy)
        ux, uy = dx / n, dy / n
        # distance from the via centre to the pad's box edge along (ux, uy)
        t = min((bb.GetRight() - p.x) / ux if ux > 1e-9 else (bb.GetLeft() - p.x) / ux if ux < -1e-9 else math.inf,
                (bb.GetBottom() - p.y) / uy if uy > 1e-9 else (bb.GetTop() - p.y) / uy if uy < -1e-9 else math.inf)
        d = t + via.GetWidth(pcbnew.F_Cu) / 2 + pcbnew.FromMM(GAP)
        if all(abs(ux - u) > 1e-6 or abs(uy - v) > 1e-6 for (u, v), _ in out):
            out += [((ux, uy), d), ((ux, uy), d + pcbnew.FromMM(0.3))]
    return out


def track(board, a, b, w, layer, net):
    t = pcbnew.PCB_TRACK(board)
    t.SetStart(a); t.SetEnd(b)
    t.SetWidth(pcbnew.FromMM(w)); t.SetLayer(layer); t.SetNet(net)
    board.Add(t)
    return t.m_Uuid.AsString()


def find(board, uuid):
    return next((t for t in board.GetTracks() if t.m_Uuid.AsString() == uuid), None)


def apply(board, st):
    """Move the via to its next candidate; record what to undo."""
    via = find(board, st["via"])
    p = pcbnew.VECTOR2I(*st["origin"])
    (ux, uy), d = st["cands"][st["i"]]
    q = pcbnew.VECTOR2I(int(p.x + ux * d), int(p.y + uy * d))
    via.SetPosition(q)
    net, w = via.GetNet(), width(via.GetNetname())
    pad_layer = pcbnew.F_Cu if st["layer"] == pcbnew.F_Cu else pcbnew.B_Cu
    other = pcbnew.B_Cu if pad_layer == pcbnew.F_Cu else pcbnew.F_Cu
    st["added"] = [track(board, p, q, min(w, st["pad_w"]), pad_layer, net)]
    st["moved"] = []
    need_stub = False
    for t in board.GetTracks():
        if t.GetClass() != "PCB_TRACK" or t.GetNetCode() != net.GetNetCode() or t.GetLayer() != other:
            continue
        for is_start, end, far in ((True, t.GetStart(), t.GetEnd()), (False, t.GetEnd(), t.GetStart())):
            if same(end, p):
                along = (far.x - p.x) * ux + (far.y - p.y) * uy
                across = abs((far.x - p.x) * uy - (far.y - p.y) * ux)
                if across < 1000 and along > d + pcbnew.FromMM(0.05):
                    (t.SetStart if is_start else t.SetEnd)(q)  # just shorten it
                    st["moved"].append((t.m_Uuid.AsString(), (p.x, p.y), is_start))
                else:
                    need_stub = True
    if need_stub:
        st["added"].append(track(board, p, q, w, other, net))


def undo(board, st):
    find(board, st["via"]).SetPosition(pcbnew.VECTOR2I(*st["origin"]))
    for u in st["added"]:
        board.Remove(find(board, u))
    for u, (x, y), was_start in st["moved"]:
        t = find(board, u)
        (t.SetStart if was_start else t.SetEnd)(pcbnew.VECTOR2I(x, y))
    st["added"], st["moved"] = [], []


def main(path="geq.kicad_pcb"):
    board = pcbnew.LoadBoard(path)
    todo = []
    for v in board.GetTracks():
        if v.GetClass() == "PCB_VIA":
            pad = in_pad(board, v)
            if pad:
                todo.append({"via": v.m_Uuid.AsString(), "origin": (v.GetPosition().x, v.GetPosition().y),
                             "layer": pcbnew.F_Cu if pad.IsOnLayer(pcbnew.F_Cu) else pcbnew.B_Cu,
                             "pad_w": pcbnew.ToMM(min(pad.GetSize().x, pad.GetSize().y)),
                             "cands": candidates(board, v, pad), "i": 0, "added": [], "moved": [],
                             "name": f"{pad.GetParentFootprint().GetReference()}.{pad.GetNumber()}"})
    print(f"{len(todo)} vias in SMD pads")
    for st in todo:
        apply(board, st)
    pcbnew.SaveBoard(path, board)

    pending = todo
    for rnd in range(40):
        d = drc(path)
        bad = {i["uuid"] for v in d["violations"] if v["type"] in CROWDED for i in v["items"]}
        crowded = [st for st in pending if bad & {st["via"], *st["added"]}]
        if not crowded:
            break
        board = pcbnew.LoadBoard(path)
        for st in crowded:
            undo(board, st)
            st["i"] += 1
            if st["i"] < len(st["cands"]):
                apply(board, st)
        pcbnew.SaveBoard(path, board)
        pending = [st for st in crowded if st["i"] < len(st["cands"])]
        print(f"round {rnd + 1}: {len(pending)} vias trying another direction")
    stuck = [st for st in todo if st["i"] >= len(st["cands"])]
    drop_redundant(path, stuck)
    drc(path)                     # refill the pours around the moved vias


def drop_redundant(path, stuck):
    """A via that can't move may not be needed: the pad can reach its net
    through the pour.  Delete it if DRC finds nothing newly unconnected."""
    left = []
    for st in stuck:
        before = len(drc(path)["unconnected_items"])
        saved = open(path).read()
        board = pcbnew.LoadBoard(path)
        board.Remove(find(board, st["via"]))
        pcbnew.SaveBoard(path, board)
        if len(drc(path)["unconnected_items"]) > before:
            open(path, "w").write(saved)
            left.append(st["name"])
        else:
            print(f"{st['name']}: via not needed, removed")
    if left:
        print("left in their pads (no clean direction):", ", ".join(left))


if __name__ == "__main__":
    main()
