"""Top view, to scale, of the upright's step-4 setup: milling an end with
the part against a stop.  Writes drawings/setup-upright-ends.svg.

Inches throughout.  Table width and T-slot layout measured from a photo of
the table with a rule across it (December 2026): about 7" wide, three
slots about 0.5" wide on 2.48" (63 mm) centers, the middle one centered.
"""

TABLE_W = 7.0                         # Y
SLOT_Y = [TABLE_W / 2 - 2.48, TABLE_W / 2, TABLE_W / 2 + 2.48]   # slot centerlines from the front edge
SLOT_W = 0.47                         # 12 mm
PART_X, PART_Y = 4.724, 4.567         # finished upright, lying flat
CUT = 0.375                           # end mill
Y_TRAVEL = 6.3

S = 40                                # px per inch
M = 1.0                               # margin, inches
VIEW_X0, VIEW_X1 = 6.0, 26.0          # the part of the table to show


def px(x, y):
    """Table coords (X right, Y back) -> SVG px (Y down)."""
    return (x - VIEW_X0 + M) * S, (TABLE_W - y + M) * S + 30


out = []


def rect(x0, y0, x1, y1, fill="none", stroke="#222", w=1.5, dash=None, op=1.0):
    (a, b), (c, d) = px(x0, y1), px(x1, y0)
    da = f' stroke-dasharray="{dash}"' if dash else ""
    out.append(f'<rect x="{a:.1f}" y="{b:.1f}" width="{c - a:.1f}" height="{d - b:.1f}" '
               f'fill="{fill}" fill-opacity="{op}" stroke="{stroke}" stroke-width="{w}"{da}/>')


def line(x0, y0, x1, y1, stroke="#222", w=1.5, dash=None, arrow=False):
    (a, b), (c, d) = px(x0, y0), px(x1, y1)
    da = f' stroke-dasharray="{dash}"' if dash else ""
    mk = ' marker-end="url(#arr)"' if arrow else ""
    out.append(f'<line x1="{a:.1f}" y1="{b:.1f}" x2="{c:.1f}" y2="{d:.1f}" stroke="{stroke}" stroke-width="{w}"{da}{mk}/>')


def circle(x, y, r, fill="none", stroke="#222", w=1.5):
    a, b = px(x, y)
    out.append(f'<circle cx="{a:.1f}" cy="{b:.1f}" r="{r * S:.1f}" fill="{fill}" stroke="{stroke}" stroke-width="{w}"/>')


def text(x, y, s, size=13, anchor="start", weight="normal", fill="#222"):
    a, b = px(x, y)
    out.append(f'<text x="{a:.1f}" y="{b:.1f}" font-family="DejaVu Sans, sans-serif" font-size="{size}" '
               f'text-anchor="{anchor}" font-weight="{weight}" fill="{fill}">{s}</text>')


def step_clamp(stud_x, stud_y, pad_x, pad_y, label=None):
    """A step clamp seen from above: bar from the step block past the stud to the pad."""
    import math
    dx, dy = pad_x - stud_x, pad_y - stud_y
    L = math.hypot(dx, dy)
    ux, uy = dx / L, dy / L
    back_x, back_y = stud_x - ux * 2.2, stud_y - uy * 2.2          # step block end
    nx, ny = -uy * 0.35, ux * 0.35
    pts = [(back_x + nx, back_y + ny), (pad_x + nx, pad_y + ny), (pad_x - nx, pad_y - ny), (back_x - nx, back_y - ny)]
    p = " ".join(f"{a:.1f},{b:.1f}" for a, b in (px(*q) for q in pts))
    out.append(f'<polygon points="{p}" fill="#555" fill-opacity="0.75" stroke="#111" stroke-width="1.2"/>')
    rect(back_x - 0.6, back_y - 0.5, back_x + 0.6, back_y + 0.5, fill="#888", op=0.8, w=1)   # step block
    circle(stud_x, stud_y, 0.22, fill="#ddd", stroke="#111")                                  # stud + nut
    circle(pad_x - ux * 0.25, pad_y - uy * 0.25, 0.18, fill="#c33", stroke="#811", w=1)        # pad
    if label:
        text(back_x, back_y - 0.85, label, size=11, anchor="middle")


# table and slots
rect(VIEW_X0 - 0.5, 0, VIEW_X1 + 0.5, TABLE_W, fill="#e8e8e8", w=2)
for y in SLOT_Y:
    rect(VIEW_X0 - 0.5, y - SLOT_W / 2, VIEW_X1 + 0.5, y + SLOT_W / 2, fill="#b9b9b9", w=0.8)
text(VIEW_X0 - 0.4, TABLE_W + 0.25, "back of the table (column side)", size=12)
text(VIEW_X0 - 0.4, -0.45, "front of the table (you)", size=12)

# part, in the middle of the table
x0 = 13.5
x1 = x0 + PART_X
stop_front = SLOT_Y[2] - 0.5           # stop bar's front face
y1 = stop_front
y0 = y1 - PART_Y

rect(x0, y0, x1, y1, fill="#cfd8e6", stroke="#234", w=2)
# parallels under the part (dashed, inside the outline)
for yy in (y0 + 0.6, y1 - 0.9):
    rect(x0 + 0.4, yy, x1 - 0.4, yy + 0.3, fill="none", stroke="#46a", w=1.2, dash="5,3")
text((x0 + x1) / 2, (y0 + y1) / 2 + 0.2, "upright", size=15, anchor="middle", weight="bold")
text((x0 + x1) / 2, (y0 + y1) / 2 - 0.25, "4.724 × 4.567, lying flat", size=11, anchor="middle")
text((x0 + x1) / 2, y0 + 0.3, "parallels underneath (dashed)", size=10, anchor="middle", fill="#46a")

# stop: 4" of 1" square bar, shorter than the part so the cutter clears it at
# both ends, bolted down through two holes into the back slot (no clamp arms)
sx0, sx1 = x0 + 0.35, x1 - 0.35
rect(sx0, stop_front, sx1, stop_front + 1.0, fill="#9db08a", stroke="#353", w=2)
for bx_ in (sx0 + 0.6, sx1 - 0.6):
    circle(bx_, SLOT_Y[2], 0.25, fill="#ddd", stroke="#111")
    circle(bx_, SLOT_Y[2], 0.1, fill="#111", stroke="#111", w=0.5)
text((sx0 + sx1) / 2, stop_front + 1.3, "stop: 4″ of 1″ square bar, bolted through two holes into the slot", size=11, anchor="middle")
text((sx0 + sx1) / 2, stop_front + 1.65, "shorter than the part, so the end mill clears it at both ends", size=11, anchor="middle")

# part clamps, from the right end, studs in the middle and front slots
step_clamp(x1 + 1.3, SLOT_Y[1], x1 - 1.4, SLOT_Y[1] + 0.2)
step_clamp(x1 + 1.3, SLOT_Y[0], x1 - 1.4, max(SLOT_Y[0], y0 + 0.45))
text(x1 + 3.6, (SLOT_Y[0] + SLOT_Y[1]) / 2 + 0.1, "part clamps,", size=11, anchor="middle")
text(x1 + 3.6, (SLOT_Y[0] + SLOT_Y[1]) / 2 - 0.25, "from the right end", size=11, anchor="middle")

# cutter at the left end, feeding in Y toward the stop
cx = x0 - CUT / 2
circle(cx, y0 - 0.35, CUT / 2, fill="#f2c94c", stroke="#a07800", w=1.5)
line(cx, y0 - 0.1, cx, y1 - 0.35, stroke="#a07800", w=2, arrow=True)
text(cx - 0.45, (y0 + y1) / 2 + 0.6, "3/8″ end mill", size=11, anchor="end")
text(cx - 0.45, (y0 + y1) / 2 + 0.25, "feeds in Y toward", size=11, anchor="end")
text(cx - 0.45, (y0 + y1) / 2 - 0.1, "the stop: the cut", size=11, anchor="end")
text(cx - 0.45, (y0 + y1) / 2 - 0.45, "pushes the part into it", size=11, anchor="end")
text(cx - 0.45, y1 - 0.15, "reaches the back corner", size=10, anchor="end", fill="#a07800")

# Y travel needed
line(cx - 2.9, y0 - 0.35, cx - 2.9, y1 - 0.05, stroke="#888", w=1, dash="3,3")
text(cx - 3.0, y0 - 0.7, f"Y travel used ≈ {PART_Y + 0.4:.1f}″ of {Y_TRAVEL}″", size=11, anchor="middle", fill="#555")

# scale bar
bx, by = VIEW_X0, -1.1
line(bx, by, bx + 2, by, w=2)
for i in range(3):
    line(bx + i, by - 0.1, bx + i, by + 0.1, w=1.5)
text(bx + 2.2, by - 0.1, "2 in", size=11)

W = (VIEW_X1 - VIEW_X0 + 2 * M) * S
H = (TABLE_W + 2 * M) * S + 110
head = (f'<svg xmlns="http://www.w3.org/2000/svg" width="{W:.0f}" height="{H:.0f}" viewBox="0 0 {W:.0f} {H:.0f}">'
        '<defs><marker id="arr" markerWidth="10" markerHeight="10" refX="8" refY="3" orient="auto">'
        '<path d="M0,0 L8,3 L0,6 z" fill="#a07800"/></marker></defs>'
        f'<rect width="100%" height="100%" fill="white"/>'
        '<text x="20" y="26" font-family="DejaVu Sans, sans-serif" font-size="18" font-weight="bold">'
        'Upright, step 4: milling the left end against the stop (top view, to scale)</text>')
note = ('<text x="20" y="{y:.0f}" font-family="DejaVu Sans, sans-serif" font-size="12" fill="#444">{s}</text>')
foot = [
    "Table and slots as measured: about 7″ wide, three T-slots 2.48″ (63 mm) apart, the middle one centered.",
    "For the right end, move both part clamps to the left end, studs in the same two slots; the stop stays put.",
]
tail = "".join(note.format(y=H - 40 + 18 * i, s=s) for i, s in enumerate(foot))
open("drawings/setup-upright-ends.svg", "w").write(head + "".join(out) + tail + "</svg>")
print("wrote drawings/setup-upright-ends.svg")
