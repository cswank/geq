"""Shop drawings from an OpenSCAD model's drawing() feature list.

  python3 drawings.py base/base.scad base/drawings

One letter-size landscape page per part: its views to scale with overall
dimensions and a datum mark, and a table of every feature's position from
the datum for setting up on a DRO.  The model is in mm; everything printed
is in inches (lengths in notes are written "{mm}" and converted here).  Writes one SVG per part
and, with rsvg-convert on the PATH, a combined PDF.
"""

import json
import re
import math
import os
import shutil
import subprocess
import sys
import tempfile
from collections import OrderedDict
from xml.sax.saxutils import escape

PAGE_W, PAGE_H = 279.4, 215.9
VIEW_BOX = (8, 29, 160, 207)          # x0, y0, x1, y1 for the views
TABLE_X0, TABLE_X1 = 176, 272
SCALES = [1, 0.5, 0.4, 0.25]          # 1:1, 1:2, 1:2.5, 1:4
VIEW_ORDER = ["top", "outer", "front", "side", "bottom", "inner"]
VIEW_TITLE = {"top": "TOP", "front": "FRONT (y=0 face)", "side": "SIDE (x=0 face)",
              "bottom": "BOTTOM (part flipped over its X axis)",
              "outer": "OUTER FACE", "inner": "INNER FACE (part turned around left to right)"}
FONT = 'font-family="DejaVu Sans, Arial, sans-serif"'


def load(scad):
    with tempfile.TemporaryDirectory() as tmp:
        echo = os.path.join(tmp, "drawing.echo")       # openscad writes echo output to the file
        out = subprocess.run(["openscad", "-D", 'part="drawing"', "-o", echo, scad], capture_output=True, text=True)
        text = open(echo).read() if os.path.exists(echo) else ""
    for line in (text + out.stderr).splitlines():
        if line.startswith("ECHO: drawing = "):
            return json.loads(line.split("=", 1)[1])
    raise SystemExit(f"no drawing() echo from {scad}:\n{out.stderr[-2000:]}")


def inch(mm, places=4):
    return f"{mm / 25.4:.{places}f}"


def note(s):
    """Notes give lengths as {mm}; print them in inches."""
    def conv(m):
        mm = float(m.group(1))
        return inch(mm, 3 if abs(mm) >= 0.5 else 4) + "″"      # tolerances need the 4th place
    return re.sub(r"\{(-?[\d.]+)\}", conv, s)


def fmt(v):
    return f"{v:.2f}".rstrip("0").rstrip(".") if abs(v - round(v)) > 1e-6 else f"{round(v)}"


class Svg:
    def __init__(self):
        self.items = []

    def add(self, s):
        self.items.append(s)

    def line(self, x1, y1, x2, y2, w=0.25, dash=None, color="black"):
        d = f' stroke-dasharray="{dash}"' if dash else ""
        self.add(f'<line x1="{x1:.3f}" y1="{y1:.3f}" x2="{x2:.3f}" y2="{y2:.3f}" stroke="{color}" stroke-width="{w}"{d}/>')

    def poly(self, pts, w=0.35, close=True, dash=None):
        d = f' stroke-dasharray="{dash}"' if dash else ""
        tag = "polygon" if close else "polyline"
        p = " ".join(f"{x:.3f},{y:.3f}" for x, y in pts)
        self.add(f'<{tag} points="{p}" fill="none" stroke="black" stroke-width="{w}"{d}/>')

    def circle(self, x, y, r, w=0.3):
        self.add(f'<circle cx="{x:.3f}" cy="{y:.3f}" r="{r:.3f}" fill="none" stroke="black" stroke-width="{w}"/>')

    def text(self, x, y, s, size=2.6, anchor="start", weight="normal", rot=0):
        t = f' transform="rotate({rot} {x:.3f} {y:.3f})"' if rot else ""
        self.add(f'<text x="{x:.3f}" y="{y:.3f}" font-size="{size}" {FONT} text-anchor="{anchor}" '
                 f'font-weight="{weight}"{t}>{escape(s)}</text>')

    def arrow(self, x, y, ang):
        a = math.radians(ang)
        p1 = (x - 2 * math.cos(a) + 0.6 * math.sin(a), y - 2 * math.sin(a) - 0.6 * math.cos(a))
        p2 = (x - 2 * math.cos(a) - 0.6 * math.sin(a), y - 2 * math.sin(a) + 0.6 * math.cos(a))
        self.add(f'<polygon points="{x:.3f},{y:.3f} {p1[0]:.3f},{p1[1]:.3f} {p2[0]:.3f},{p2[1]:.3f}" fill="black"/>')

    def save(self, path):
        with open(path, "w") as f:
            f.write(f'<svg xmlns="http://www.w3.org/2000/svg" width="{PAGE_W}mm" height="{PAGE_H}mm" '
                    f'viewBox="0 0 {PAGE_W} {PAGE_H}">\n<rect width="100%" height="100%" fill="white"/>\n')
            f.write("\n".join(self.items))
            f.write("\n</svg>\n")


def arc_points(cu, cv, r, a0, a1, n=48):
    return [(cu + r * math.cos(math.radians(a0 + (a1 - a0) * i / n)),
             cv + r * math.sin(math.radians(a0 + (a1 - a0) * i / n))) for i in range(n + 1)]


def slot_outline(cu, cv, r, a0, a1, w):
    """Closed outline of an arc slot of width w (outer arc, cap, inner arc, cap)."""
    outer = arc_points(cu, cv, r + w / 2, a0, a1)
    inner = arc_points(cu, cv, r - w / 2, a1, a0)
    cap = lambda a, a_from: arc_points(cu + r * math.cos(math.radians(a)), cv + r * math.sin(math.radians(a)),
                                       w / 2, a_from, a_from + 180, 16)
    return outer + cap(a1, a1) + inner + cap(a0, a0 + 180)


def line_slot(u0, v0, u1, v1, w):
    """Closed outline of a straight slot of width w between two centers."""
    a = math.degrees(math.atan2(v1 - v0, u1 - u0))
    return arc_points(u1, v1, w / 2, a - 90, a + 90, 16) + arc_points(u0, v0, w / 2, a + 90, a + 270, 16)


def view_extent(feats):
    pts = []
    for f in feats:
        k = f[1]
        if k == "outline":
            pts += f[2]
        elif k == "hole":
            u, v, d = f[2], f[3], f[4]
            pts += [(u - d / 2, v - d / 2), (u + d / 2, v + d / 2)]
        elif k == "rect":
            pts += [(f[2], f[3]), (f[4], f[5])]
        elif k == "arc":
            pts += slot_outline(*f[2:8])
        elif k == "slot":
            pts += line_slot(*f[2:7])
    us, vs = [p[0] for p in pts], [p[1] for p in pts]
    return min(us), min(vs), max(us), max(vs)


def layout(views, scale):
    """Pack view boxes (with room for dimensions and titles) into rows."""
    pad_l, pad_b, pad_t, gap = 16, 16, 4, 6
    x0, y0, x1, y1 = VIEW_BOX
    rows, row, row_w = [], [], 0
    for name, ext in views:
        w = (ext[2] - ext[0]) * scale + pad_l
        if row and row_w + gap + w > x1 - x0:
            rows.append(row); row, row_w = [], 0
        row.append((name, ext, w)); row_w += (gap if row_w else 0) + w
    if row:
        rows.append(row)
    placed, y = [], y0
    for row in rows:
        h = max((e[3] - e[1]) * scale for _, e, _ in row) + pad_b + pad_t
        x = x0
        for name, ext, w in row:
            if w > x1 - x0:
                return None
            placed.append((name, ext, x + pad_l, y + pad_t + max((e[3] - e[1]) * scale for _, e, _ in row)))
            x += w + gap
        y += h + gap
    return placed if y - gap <= y1 else None


def draw_part(part, path, page, title):
    name, qty, stock, size, feats = part
    by_view = OrderedDict((v, [f for f in feats if f[0] == v]) for v in VIEW_ORDER if any(f[0] == v for f in feats))
    views = [(v, view_extent(fs)) for v, fs in by_view.items()]
    scale = placed = None
    for s in SCALES:
        placed = layout(views, s)
        if placed:
            scale = s
            break
    if not placed:
        raise SystemExit(f"{name}: views don't fit the page")

    notes = [f[2] for f in feats if f[1] == "note"]
    blank = [f[2] for f in feats if f[1] == "blank"]      # a part can say its own saw cut
    feats = [f for f in feats if f[1] not in ("note", "blank")]
    by_view = OrderedDict((v, [f for f in feats if f[0] == v]) for v in VIEW_ORDER if any(f[0] == v for f in feats))

    # feature IDs: one letter per distinct operation, numbered per instance
    groups = OrderedDict()
    for f in feats:
        if f[1] in ("hole", "arc", "rect", "slot"):
            groups.setdefault((f[0], f[-1]), []).append(f)
    ids = {}
    for gi, (key, fs) in enumerate(groups.items()):
        letter = chr(ord("A") + gi)
        for i, f in enumerate(fs):
            ids[id(f)] = f"{letter}{i + 1}" if len(fs) > 1 else letter

    svg = Svg()
    header(svg, name, f"Qty {qty}   ·   Stock: {stock}   ·   Finished {inch(size[0], 3)} × {inch(size[1], 3)} × "
           f"{inch(size[2], 3)} in", title, page, line2=blank[0] if blank else saw_blank(name, stock, size))
    svg.text(PAGE_W - 8, 17, f"inches · ⊕ = datum (0,0) · scale 1:{fmt(1 / scale)} · break all edges",
             size=3, anchor="end")

    for vname, ext, ox, oy in placed:
        fs = by_view[vname]
        umin, vmin, umax, vmax = ext
        tx = lambda u: ox + (u - umin) * scale
        ty = lambda v: oy - (v - vmin) * scale
        for f in fs:
            k = f[1]
            if k == "outline":
                svg.poly([(tx(u), ty(v)) for u, v in f[2]], w=0.45)
            elif k == "hole":
                u, v, d = f[2], f[3], f[4]
                x, y, r = tx(u), ty(v), max(d / 2 * scale, 0.5)
                svg.circle(x, y, r)
                c = r + 1.2
                svg.line(x - c, y, x + c, y, w=0.15, dash="1.2,0.6")
                svg.line(x, y - c, x, y + c, w=0.15, dash="1.2,0.6")
                svg.text(x + r + 0.8, y - r - 0.6, ids[id(f)], size=2.4, weight="bold")
            elif k == "rect":
                u0, v0, u1, v1 = f[2:6]
                svg.poly([(tx(u0), ty(v0)), (tx(u1), ty(v0)), (tx(u1), ty(v1)), (tx(u0), ty(v1))])
                svg.text(tx(u1) + 0.8, ty(v1) - 0.6, ids[id(f)], size=2.4, weight="bold")
            elif k == "slot":
                u0, v0, u1, v1, w = f[2:7]
                svg.poly([(tx(u), ty(v)) for u, v in line_slot(u0, v0, u1, v1, w)], w=0.35)
                for pu, pv in ((u0, v0), (u1, v1)):
                    svg.line(tx(pu) - 1, ty(pv), tx(pu) + 1, ty(pv), w=0.15)
                    svg.line(tx(pu), ty(pv) - 1, tx(pu), ty(pv) + 1, w=0.15)
                svg.text(tx(max(u0, u1)) + w / 2 * scale + 0.8, ty(max(v0, v1)), ids[id(f)], size=2.4, weight="bold")
            elif k == "arc":
                cu, cv, r, a0, a1, w = f[2:8]
                svg.poly([(tx(u), ty(v)) for u, v in slot_outline(cu, cv, r, a0, a1, w)], w=0.35)
                svg.poly([(tx(u), ty(v)) for u, v in arc_points(cu, cv, r, a0, a1)], w=0.15, close=False, dash="2,1")
                for a in (a0, a1):
                    pu, pv = cu + r * math.cos(math.radians(a)), cv + r * math.sin(math.radians(a))
                    svg.line(tx(pu) - 1, ty(pv), tx(pu) + 1, ty(pv), w=0.15)
                    svg.line(tx(pu), ty(pv) - 1, tx(pu), ty(pv) + 1, w=0.15)
                mid = math.radians((a0 + a1) / 2)
                svg.text(tx(cu + (r + w) * math.cos(mid)), ty(cv + (r + w) * math.sin(mid)), ids[id(f)],
                         size=2.4, weight="bold")
        # datum
        dx, dy = tx(0), ty(0)
        svg.circle(dx, dy, 1.2, w=0.3)
        svg.line(dx - 2, dy, dx + 2, dy, w=0.3); svg.line(dx, dy - 2, dx, dy + 2, w=0.3)
        # overall dimensions
        yb = ty(vmin) + 6
        svg.line(tx(umin), ty(vmin) + 1, tx(umin), yb + 1, w=0.15)
        svg.line(tx(umax), ty(vmin) + 1, tx(umax), yb + 1, w=0.15)
        svg.line(tx(umin), yb, tx(umax), yb, w=0.2)
        svg.arrow(tx(umin), yb, 180); svg.arrow(tx(umax), yb, 0)
        span = umax - umin
        svg.text((tx(umin) + tx(umax)) / 2, yb - 0.8, f"{inch(span, 3)}″", size=2.6, anchor="middle")
        xl = tx(umin) - 6
        svg.line(tx(umin) - 1, ty(vmin), xl - 1, ty(vmin), w=0.15)
        svg.line(tx(umin) - 1, ty(vmax), xl - 1, ty(vmax), w=0.15)
        svg.line(xl, ty(vmin), xl, ty(vmax), w=0.2)
        svg.arrow(xl, ty(vmax), -90); svg.arrow(xl, ty(vmin), 90)
        h = vmax - vmin
        svg.text(xl - 0.8, (ty(vmin) + ty(vmax)) / 2, f"{inch(h, 3)}″", size=2.6, anchor="middle", rot=-90)
        svg.text(tx(umin), yb + 5, VIEW_TITLE[vname], size=2.8, weight="bold")

    # feature table
    y = 33
    cols = [TABLE_X0, TABLE_X0 + 22, TABLE_X0 + 40, TABLE_X0 + 62]
    svg.text(cols[0], y, "ID", size=2.6, weight="bold")
    svg.text(cols[1], y, "view", size=2.6, weight="bold")
    svg.text(cols[2], y, "X in", size=2.6, weight="bold")
    svg.text(cols[3], y, "Y in", size=2.6, weight="bold")
    y += 1.5
    svg.line(TABLE_X0, y, TABLE_X1, y, w=0.3)
    for (vname, text), fs in groups.items():
        y += 4.2
        for chunk in wrap(note(text), 52):
            svg.text(cols[0], y, chunk, size=2.4, weight="bold")
            y += 3.2
        for f in fs:
            fid = ids[id(f)]
            if f[1] == "hole":
                rows = [(fid, f[2], f[3])]
            elif f[1] == "rect":
                rows = [(fid + " corner", f[2], f[3]), ("", f[4], f[5])]
            elif f[1] == "slot":
                rows = [(fid + " end", f[2], f[3]), ("  end", f[4], f[5]), (f"  width {inch(f[6], 3)}″", None, None)]
            else:
                cu, cv, r, a0, a1, w = f[2:8]
                rows = [(fid + " center", cu, cv)]
                for tag, a in (("end", a0), ("end", a1)):
                    rows.append((f"  {tag} {fmt(a)}°", cu + r * math.cos(math.radians(a)), cv + r * math.sin(math.radians(a))))
                rows.append((f"  R {inch(r)}″  width {inch(w, 3)}″", None, None))
            for label, u, v in rows:
                svg.text(cols[0], y, label, size=2.4)
                if not label.startswith("  "):
                    svg.text(cols[1], y, vname, size=2.4)
                if u is not None:
                    svg.text(cols[2], y, inch(u), size=2.4)
                    svg.text(cols[3], y, inch(v), size=2.4)
                y += 3.2
        if y > PAGE_H - 12:
            raise SystemExit(f"{name}: feature table runs off the page")
    extra = []
    if notes:
        if y + 8 + notes_height(notes, 56) <= PAGE_H - 10:
            write_notes(svg, cols[0], y + 4.2, notes, 56)
        else:
            svg.text(cols[0], y + 6, "Notes and machining sequence: next page", size=2.6, weight="bold")
            cont = Svg()
            header(cont, f"{name} — notes and sequence", "", title, page)
            if 33 + notes_height(notes, 120) <= PAGE_H - 10:
                write_notes(cont, 8, 33, notes, 120)
            else:                                     # two columns, split between notes
                w = 96
                split = len(notes)
                while split > 1 and 33 + notes_height(notes[:split], w) > PAGE_H - 10:
                    split -= 1
                if 33 + notes_height(notes[split:], w) > PAGE_H - 10:
                    raise SystemExit(f"{name}: notes run off the notes page")
                write_notes(cont, 8, 33, notes[:split], w)
                write_notes(cont, PAGE_W / 2 + 2, 33, notes[split:], w, title="Notes (continued)")
            extra_path = path.replace(".svg", "-notes.svg")
            cont.save(extra_path)
            extra.append(extra_path)
    svg.save(path)
    return [path] + extra


def is_step(n):
    return bool(re.match(r"\d+\. ", n))


def notes_height(notes, width):
    return 4.2 + sum(3.6 + 3.2 * (len(wrap(note(n), width)) - 1) for n in notes)


def write_notes(svg, x, y, notes, width, title="Notes"):
    """Bulleted notes; ones starting "1. ", "2. " ... print as numbered steps."""
    svg.text(x, y, title, size=2.6, weight="bold")
    for n in notes:
        y += 3.6
        lines = wrap(note(n), width)
        for i, chunk in enumerate(lines):
            lead = "" if is_step(n) else "• "
            indent = 0 if i == 0 else (4 if is_step(n) else 2.5)
            svg.text(x + indent, y, (lead if i == 0 else "") + chunk, size=2.4)
            if i < len(lines) - 1:
                y += 3.2
    return y


def header(svg, name, subtitle, title, page, line2=""):
    svg.line(8, 25, PAGE_W - 8, 25, w=0.4)
    svg.text(8, 10, name, size=5, weight="bold")
    if subtitle:
        svg.text(8, 16, subtitle, size=3)
    if line2:
        svg.text(8, 21.5, line2, size=3, weight="bold")
    sheet = f"   sheet {page}" if page else ""
    svg.text(PAGE_W - 8, 10, f"GEQ mount — {title}{sheet}", size=3, anchor="end")


# Shop practice for the cover page: (heading, paragraph) pairs, two columns.
COVER = [
    ("The datum (0,0)",
     "Every position in a hole table is measured from one reference point, the datum, marked ⊕ on each view: "
     "a corner for square parts, the center for round ones. X is to the right and Y is up as the view is drawn. "
     "Because every hole comes from the same point, small errors don't add up from hole to hole. Before you "
     "drill, mark the datum corner on the part with a marker, on both faces if it will be flipped."),
    ("The views",
     "TOP / OUTER is the face you see with the part as drawn. BOTTOM is the part flipped over its long edge, "
     "like turning a page: the datum moves to the corner that is now lower-left. INNER is the part turned around "
     "left to right. Each view's table uses its own datum corner."),
    ("Square the stock first",
     "The datum edges must be straight and square. Face the top. Put that face against the fixed jaw, with a round "
     "bar between the part and the movable jaw, and mill the second side. Second side down on parallels, first face "
     "against the fixed jaw again: mill the third side. Then the fourth. Ends last, with the part standing on end "
     "against a square or indicated in. Tap the part down onto the parallels with a soft mallet until they won't wiggle."),
    ("Indicating a part square",
     "Lines an edge up with the X travel so every hole lands true to it. Put a dial test indicator in the "
     "spindle. Snug the clamps lightly. Touch the indicator to the edge near one end with about a quarter turn of "
     "preload and zero the dial. Crank X to the other end (don't touch Y) and read it: tap the plate with a soft "
     "mallet by about half the reading, go back, re-zero, repeat until it stays within 0.001″ end to end. Tighten "
     "the clamps a little at a time in a crisscross, then check once more. Use the factory edge for the first "
     "setup and a milled edge after that. On the rotary table, turn its handwheel instead of moving the part."),
    ("Finding zero with an edge finder",
     "Use a 0.200″ edge finder at 800–1000 rpm. Bring it slowly toward the datum's X edge; when the tip kicks "
     "sideways, the spindle center is 0.100″ from the edge. Raise it, move 0.100″ farther toward the part (in the "
     "direction you were already moving), and set the X dial collar to zero. Do the same for Y. Check by coming "
     "back to the edge once more."),
    ("Moving with the dials (no DRO)",
     "Leadscrews have backlash: the table doesn't move until the slack is taken up. Approach every position from "
     "the same direction you approached zero from; if you overshoot, back off half a turn and come in again. Count "
     "whole turns and keep a pencil tally (check how far one turn moves your table, typically 0.100″ or 0.125″). "
     "Lock the axis you aren't moving before drilling."),
    ("Holes",
     "Spot or center drill first so the drill doesn't wander. Peck deep holes and clear chips. For reamed holes, "
     "position by the dials and lock X and Y until the reamer is done: only Z moves between tools. Center drill, "
     "step up through a smaller drill, finish 1/64″ under, then ream at about a third of the drilling speed "
     "(300–400 rpm for 1/2″) with plenty of cutting fluid, feeding steadily through without stopping (a "
     "reamer that dwells cuts oversize). Never reverse it in the hole: feed out the bottom or stop and pull "
     "straight out. "
     "Start taps square: use the mill (power off, turn the chuck by hand) or a spring tap guide in the spindle. "
     "For blind tapped holes, drill about 1/8″ deeper than the thread depth. Spiral-point taps for through holes, "
     "spiral-flute for blind ones."),
    ("Big plates without a vise",
     "Clamp them to the mill table: four step clamps near the corners, each stud close to the part, the step "
     "block a little higher than the part so the clamp tilts slightly down onto it, and aluminum or paper shims "
     "under the pads. Set the part on riser bars so drills and end mills can go through into air: aluminum bars "
     "about 1″ square, a little longer than the part is wide, with their tops milled in one vise setup so they "
     "are exactly the same height (or a matched set of parallels or 1-2-3 blocks). Each drawing says where the "
     "bars go: in lanes no through hole or slot crosses, inside the outline so the edges can be squared. Put "
     "every clamp pad directly over a bar, or the clamp bends the plate. "
     "Before the final tightening, run an indicator along one edge while moving X and tap the part until it reads "
     "the same end to end. Moving a clamp can shift the plate a few thousandths even with the others tight, so set "
     "them so a cut doesn't need a clamp moved; if one must move, watch an indicator on the part while you do it "
     "and re-indicate before the next pass. Better still, once a plate has through holes near its middle, bolt it "
     "down through them into a T-slot, on spacers the height of the bars: then the clamps can come off or move "
     "freely, and the edges and ends can be cut in one pass."),
    ("Counterbores and depths",
     "A counterbore sinks a socket head flush or below the face. No counterbore tool needed: an end mill the "
     "counterbore's size works (5/16″ for #8, 3/8″ for #10, 7/16″ for 1/4″ heads). Drill the clearance hole, "
     "leave X and Y locked so you're still centered on it, and plunge the end mill. A piloted counterbore "
     "centers itself and is a little faster. Either way, touch the tool on the face, zero the quill or knee "
     "there, then go to the depth listed."),
    ("Bolt circles and arcs on the rotary table",
     "Center the table under the spindle (indicate its center bore), then center the part on the table (indicate "
     "its bore or pivot hole). Move out by the radius along one axis only, and index the angles with the table "
     "handwheel. Through holes in the part can bolt it to the T-slots."),
    ("Tight fits",
     "Bores marked H7 (gear bore, pockets, bearing bores) have only about 0.001″ of tolerance. Leave 0.005″, "
     "measure with a bore gauge or telescoping gauge and micrometer, then sneak up with light finishing passes. "
     "Calipers are fine for hole positions, not for these fits."),
    ("Before anodizing",
     "Deburr every edge. Mask the H7 bores, the reamed pivot and pin holes and the dowel holes, or ream them "
     "after anodizing: anodize shrinks a bore by up to 0.001″. Run taps back through threaded holes afterward."),
]


def cover(path, title, n_parts):
    svg = Svg()
    header(svg, "How to use these drawings", f"{n_parts} parts · dimensions in inches · shop practice for a manual mill and lathe",
           title, 0)
    col_w, cols = 128, [8, 8 + 128 + 7.4]
    col, y = 0, 35
    for head, para in COVER:
        lines = wrap(para, 92)
        need = 4 + 3.4 * len(lines) + 3
        if y + need > PAGE_H - 8 and col == 0:
            col, y = 1, 35
        svg.text(cols[col], y, head, size=3, weight="bold")
        y += 4
        for line in lines:
            svg.text(cols[col], y, line, size=2.5)
            y += 3.4
        y += 3
    svg.save(path)


def frac16(x):
    """Inches rounded up to the next 1/16, as a mixed fraction: 11-5/16″."""
    n = math.ceil(x * 16 - 1e-6)
    whole, rem = divmod(n, 16)
    if rem == 0:
        return f"{whole}″"
    g = math.gcd(rem, 16)
    f = f"{rem // g}/{16 // g}"
    return f"{whole}-{f}″" if whole else f"{f}″"


def parse_len(s):
    """'1-3/4' -> 1.75, '3/4' -> 0.75, '6' -> 6.0 (inches)."""
    whole, _, frac = s.partition("-") if "/" in s and "-" in s else ("0", "", s) if "/" in s else (s, "", "")
    val = float(whole)
    if frac:
        n, den = frac.split("/")
        val += float(n) / float(den)
    return val


def stock_section(stock):
    """The stock's cross-section in inches: [t] for plate, [t, w] for flat
    bar, [a, a] for square bar, [d, d] for round bar or rod; None if unknown."""
    m = re.match(r"\s*(\d+(?:\.\d+)?)\s*mm\b", stock)
    if m:
        a = float(m.group(1)) / 25.4
        return [a, a]
    m = re.match(r"\s*([\d/\-]+)″(?:\s*×\s*([\d/\-]+)″|\s+(square))?", stock)
    if not m:
        return None
    a = parse_len(m.group(1))
    if m.group(2):
        return sorted([a, parse_len(m.group(2))])
    if m.group(3) or re.search(r"\b(round|rod)\b", stock):
        return [a, a]
    return [a]


def saw_blank(name, stock, size):
    """What to saw: the stock's section supplies the finished sizes it can
    (milled down), and every other size gets 1/16″ a side to mill clean."""
    dims = [s / 25.4 for s in size]
    section = stock_section(stock)
    if section is None:
        return ""
    free = list(dims)
    rips = []
    for c in sorted(section):                     # each stock size covers the largest finished size that fits
        fits = [x for x in free if x <= c + 1e-3]
        if fits:
            x = max(fits)
            free.remove(x)
            if c - x > 0.5:                       # a lot to mill off: saw it narrower first
                rips.append(f"rip the {frac16(c)} side to {frac16(x + 0.125)}")
    cuts = [frac16(x + 0.125) for x in sorted(free, reverse=True)]
    round_stock = bool(re.search(r"\b(round|rod)\b", stock)) or "mm" in stock.split(" ")[1:2]
    grip = " plus what the chuck needs to grip" if round_stock and free and max(free) < 3 else ""
    rip = ("; " + ", ".join(rips)) if rips else ""
    if not cuts:
        return "Saw blank: use the stock as-is" + rip
    if len(cuts) == 1:
        tail = rip[2:] if rips else ("turn to finish" if grip or round_stock else "the stock's section gives the other sizes; mill to finish")
        return f"Saw blank: {cuts[0]} long{grip}   ·   {tail}"
    return f"Saw blank: {' × '.join(cuts)} from the plate   ·   finished + 1/16″ a side to mill clean"


def wrap(s, n):
    words, lines, cur = s.split(), [], ""
    for w in words:
        if len(cur) + len(w) + 1 > n:
            lines.append(cur); cur = w
        else:
            cur = f"{cur} {w}".strip()
    return lines + [cur]


def main():
    scad, outdir = sys.argv[1], sys.argv[2]
    parts = load(scad)
    os.makedirs(outdir, exist_ok=True)
    stem = os.path.splitext(os.path.basename(scad))[0]
    title = stem.replace("_", " ")
    for old in os.listdir(outdir):
        if old.endswith(".svg") and not old.startswith("setup-"):   # setup sketches are drawn separately
            os.remove(os.path.join(outdir, old))
    paths = [os.path.join(outdir, "00-how-to-use.svg")]
    cover(paths[0], title, len(parts))
    for i, p in enumerate(parts):
        slug = re.sub(r"-+", "-", "".join(c if c.isalnum() else "-" for c in p[0].lower().split(" (")[0])).strip("-")
        path = os.path.join(outdir, f"{i + 1:02d}-{slug}.svg")
        paths += draw_part(p, path, i + 1, title)
    for f in sorted(os.listdir(outdir)):                             # letter-size setup sketches go in the PDF too
        if f.startswith("setup-") and f.endswith(".svg"):
            with open(os.path.join(outdir, f)) as fh:
                if f'width="{PAGE_W}mm"' in fh.readline():
                    paths.append(os.path.join(outdir, f))
    print(f"wrote {len(paths)} drawings to {outdir}/")
    if shutil.which("rsvg-convert"):
        pdf = os.path.join(outdir, f"{stem}-drawings.pdf")
        subprocess.run(["rsvg-convert", "-f", "pdf", "-o", pdf, *paths], check=True)
        print(f"wrote {pdf}")


if __name__ == "__main__":
    main()
