"""Setup sketch for the gear plate's C holes: the plate on the 6" rotary
table under two step clamps (dimensions match ra_housing.scad).

  python3 setup_gear_plate.py      # in cad/ra, before ../drawings.py

Writes drawings/setup-gear-plate-clamps.svg, a letter page to scale;
../drawings.py adds it to the end of the PDF.
"""

import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))
from drawings import Svg, header, write_notes  # noqa: E402

IN = 25.4
S = 0.66                         # drawing scale
W, T = 110, 23.876               # gear plate
BORE, SEAT, PCD = 63, 79, 71     # bore A, the gear's flange, the C circle
TABLE = 3 * IN
BOLT, BOLT_D = 60.5, 8           # bolt from center; M8
NOSE, TAIL = 41.5, 77            # step clamp's ends from center
CLAMP_W, CLAMP_T = 1 * IN, 0.5 * IN
HEEL0, HEEL_T, HEEL_H = 66.3, 9.5, 24.257
FIRST = {75: "18-3/4", 105: "26-1/4", 255: "63-3/4", 285: "71-1/4"}       # clear of the first clamps
SECOND = {15: "93-3/4", 165: "131-1/4", 195: "138-3/4", 345: "176-1/4"}   # after the swap, still counting
OLD, OLD_PCD = (30, 60, 120, 150, 210, 240, 300, 330), 70.23              # first C holes, not used
B = [(x, s * 48.65) for s in (-1, 1) for x in (-35, 0, 35)] + [(s * 50, y) for s in (-1, 1) for y in (-25, 25)]

svg = Svg()


def box(x0, y0, x1, y1, fill, w=0.35):
    svg.add(f'<rect x="{min(x0, x1):.3f}" y="{min(y0, y1):.3f}" width="{abs(x1 - x0):.3f}" height="{abs(y1 - y0):.3f}" '
            f'fill="{fill}" stroke="black" stroke-width="{w}"/>')


def disc(x, y, r, fill, w=0.35, dash=""):
    d = f' stroke-dasharray="{dash}"' if dash else ""
    svg.add(f'<circle cx="{x:.3f}" cy="{y:.3f}" r="{r:.3f}" fill="{fill}" stroke="black" stroke-width="{w}"{d}/>')


def dim(x0, x1, y, label):
    svg.line(x0, y, x1, y, w=0.2)
    svg.arrow(x0, y, 180)
    svg.arrow(x1, y, 0)
    svg.text((x0 + x1) / 2, y - 0.8, label, size=2.6, anchor="middle")


def plan(cx, cy):
    X, Y = lambda u: cx + u * S, lambda v: cy - v * S
    disc(cx, cy, TABLE * S, "#dddddd")
    for a, b in ((1, 0), (0, 1)):                            # T-slots
        for s in (-1, 1):
            svg.add(f'<line x1="{X(s*32*a):.3f}" y1="{Y(s*32*b):.3f}" x2="{X(s*TABLE*a):.3f}" y2="{Y(s*TABLE*b):.3f}" '
                    f'stroke="#999999" stroke-width="{9*S:.2f}"/>')
    box(X(-W / 2), Y(-W / 2), X(W / 2), Y(W / 2), "#f6f6f6", 0.5)
    disc(cx, cy, SEAT / 2 * S, "none", 0.2, "1.5,1")         # where the gear seats
    disc(cx, cy, BORE / 2 * S, "#dddddd", 0.5)
    for x, y in B:
        disc(X(x), Y(y), 2.25 * S, "white", 0.2)
    for a in OLD:
        c, s = math.cos(math.radians(a)), math.sin(math.radians(a))
        disc(X(OLD_PCD / 2 * c), Y(OLD_PCD / 2 * s), 1.725 * S, "white", 0.2)
    for a in (*FIRST, *SECOND):
        c, s = math.cos(math.radians(a)), math.sin(math.radians(a))
        disc(X(PCD / 2 * c), Y(PCD / 2 * s), 1.725 * S, "black" if a in FIRST else "#888888")
        svg.text(X(24 * c), Y(24 * s) + 0.9, f"{a}°", size=2.5, anchor="middle", weight="bold")
    for s in (-1, 1):                                        # second pair of clamps
        x0, y0, w, h = X(-CLAMP_W / 2), min(Y(s * NOSE), Y(s * TAIL)), CLAMP_W * S, (TAIL - NOSE) * S
        svg.add(f'<rect x="{x0:.3f}" y="{y0:.3f}" width="{w:.3f}" height="{h:.3f}" fill="none" stroke="black" '
                f'stroke-width="0.35" stroke-dasharray="2,1.2"/>')
        disc(cx, Y(s * BOLT), BOLT_D / 2 * S, "none", 0.25, "1.2,0.8")
    for s in (-1, 1):
        box(X(s * NOSE), Y(-CLAMP_W / 2), X(s * TAIL), Y(CLAMP_W / 2), "#c9c9c9", 0.5)
        disc(X(s * BOLT), cy, BOLT_D * S, "white", 0.3)      # washer
        disc(X(s * BOLT), cy, BOLT_D / 2 * S, "#555555")
    svg.line(cx - 3, cy, cx + 3, cy, w=0.2)
    svg.line(cx, cy - 3, cx, cy + 3, w=0.2)
    svg.text(cx, cy + 6, "A", size=3, anchor="middle", weight="bold")
    y = cy + (TABLE + 9) * S
    svg.line(X(0), cy + TABLE * S + 1, X(0), y + 1, w=0.15)
    svg.line(X(BOLT), Y(-CLAMP_W / 2) + 1, X(BOLT), y + 1, w=0.15)
    dim(X(0), X(BOLT), y, f"{BOLT / IN:.2f}″")
    svg.text(cx, y + 7, "FROM ABOVE, table at 0°, plate underside up", size=2.8, anchor="middle", weight="bold")
    svg.text(cx, y + 11, "Black: first four. Gray: after the clamp swap. White: old holes, not used.", size=2.5, anchor="middle")
    svg.text(cx, y + 14.5, "Dashed: second pair of clamps, and the gear seat (keep clamps off it)", size=2.5, anchor="middle")


def side(cx, zy):
    """Through the middle, along the clamps; zy is the table top."""
    X, Z = lambda u: cx + u * S, lambda z: zy - z * S
    box(X(-TABLE), Z(-22), X(TABLE), Z(0), "#dddddd")
    svg.line(X(-TABLE), Z(-13), X(TABLE), Z(-13), w=0.2, dash="1.5,1")
    for s in (-1, 1):
        box(X(s * BORE / 2), Z(0), X(s * W / 2), Z(T), "#f6f6f6", 0.5)
        box(X(s * HEEL0), Z(0), X(s * (HEEL0 + HEEL_T)), Z(HEEL_H), "#8f8f8f", 0.5)
        box(X(s * (BOLT - BOLT_D / 2)), Z(-12), X(s * (BOLT + BOLT_D / 2)), Z(50), "#555555")
        box(X(s * NOSE), Z(HEEL_H), X(s * TAIL), Z(HEEL_H + CLAMP_T), "#c9c9c9", 0.5)
        box(X(s * (BOLT - 7)), Z(HEEL_H + CLAMP_T), X(s * (BOLT + 7)), Z(HEEL_H + CLAMP_T + 8), "white")
    svg.text(cx, Z(T / 2) + 1, "bore A stays open", size=2.6, anchor="middle")
    svg.text(X(-W / 2) + 1, Z(T / 2) + 1, "plate", size=2.4)
    svg.text(cx, Z(-17), "rotary table", size=2.6, anchor="middle")
    hx = X(HEEL0 + HEEL_T / 2)                               # heel block callout
    svg.line(hx, Z(T / 2), hx + 1, Z(-28), w=0.2)
    svg.text(hx + 3, Z(-28) + 3, "heel block (sheet 9)", size=2.6, anchor="end")
    svg.line(X(-46), Z(HEEL_H + CLAMP_T / 2), X(-28), Z(48), w=0.2)
    svg.text(X(-27), Z(48), "step clamp", size=2.6)
    y = Z(62)
    svg.line(X(0), Z(T + 3), X(0), y - 1, w=0.15, dash="1.5,1")
    svg.line(X(NOSE), Z(HEEL_H + CLAMP_T + 1), X(NOSE), y - 1, w=0.15)
    dim(X(0), X(NOSE), y, "1.60″ min")
    svg.text(cx, Z(-22) + 12, "FROM THE SIDE", size=2.8, anchor="middle", weight="bold")


header(svg, "Gear plate: clamping for the C holes", "Two pairs of step clamps on the 6″ rotary table, underside up. Scale 1:1.5", "ra housing setup", "",
       "Sheet 1, steps 4 to 8")
plan(68, 86)
side(207, 84)
write_notes(svg, 8, 170, [
    "First pair at the middle of opposite sides, along two opposite T-slots.",
    "To swap: put the second pair on the open sides and tighten it, then take the first pair off.",
    "Tip of each clamp between 1.60″ and 2.10″ from center. The gear seat ends at 1.555″.",
    "The heel block sits past the bolt, with solid table under it on both sides of the slot.",
    "Card or thin aluminum under the tip protects the plate.",
], 78, "Clamping")
write_notes(svg, 146, 126, [f"{a}° = {t} turns" for a, t in FIRST.items()], 40, "1. Turns from 0°")
write_notes(svg, 206, 126, [f"{a}° = {t} turns" for a, t in SECOND.items()], 40, "2. After the swap, counting on")
write_notes(svg, 146, 168, [
    "Leave about 1-3/4″ of #29 drill out of the chuck, so the chuck stays above the bolts at full depth.",
    "Raise the drill above the bolts before every turn of the table.",
    "Don't do the gray four with the first clamps on: the chuck hits them.",
    "Moving out in Y instead of X? Then 3-3/4, 41-1/4, 48-3/4, 86-1/4 first; swap; 108-3/4, 116-1/4, 153-3/4, 161-1/4.",
], 78, "Drilling")
path = os.path.join(HERE, "drawings", "setup-gear-plate-clamps.svg")
svg.save(path)
print("wrote", path)
