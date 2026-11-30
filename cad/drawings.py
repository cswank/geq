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
VIEW_BOX = (8, 26, 160, 207)          # x0, y0, x1, y1 for the views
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


def draw_part(part, path, page, pages, title):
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
    feats = [f for f in feats if f[1] != "note"]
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
    # title block
    svg.line(8, 22, PAGE_W - 8, 22, w=0.4)
    svg.text(8, 10, name, size=5, weight="bold")
    svg.text(8, 17, f"Qty {qty}   ·   Stock: {stock}   ·   Finished {inch(size[0], 3)} × {inch(size[1], 3)} × "
             f"{inch(size[2], 3)} in", size=3)
    svg.text(PAGE_W - 8, 10, f"GEQ mount — {title}   {page}/{pages}", size=3, anchor="end")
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
    y = 30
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
    if notes:
        y += 4.2
        svg.text(cols[0], y, "Notes", size=2.6, weight="bold")
        for n in notes:
            y += 3.6
            for i, chunk in enumerate(wrap(note(n), 56)):
                svg.text(cols[0] + (0 if i == 0 else 2.5), y, ("• " if i == 0 else "") + chunk, size=2.4)
                y += 3.2 if i < len(wrap(note(n), 56)) - 1 else 0
        if y > PAGE_H - 10:
            raise SystemExit(f"{name}: notes run off the page")
    svg.save(path)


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
    paths = []
    for i, p in enumerate(parts):
        slug = re.sub(r"-+", "-", "".join(c if c.isalnum() else "-" for c in p[0].lower().split(" (")[0])).strip("-")
        path = os.path.join(outdir, f"{i + 1:02d}-{slug}.svg")
        draw_part(p, path, i + 1, len(parts), stem.replace("_", " "))
        paths.append(path)
    print(f"wrote {len(paths)} drawings to {outdir}/")
    if shutil.which("rsvg-convert"):
        pdf = os.path.join(outdir, f"{stem}-drawings.pdf")
        subprocess.run(["rsvg-convert", "-f", "pdf", "-o", pdf, *paths], check=True)
        print(f"wrote {pdf}")


if __name__ == "__main__":
    main()
