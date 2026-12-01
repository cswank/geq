// Vixen saddle for the Dec output flange.
//
// Frame: z = 0 is the bottom face, which sits on the output spacer; the
// Dec axis runs up through (0, 0).  The dovetail runs along X and is
// centered on the Dec axis.
//
// One side is a fixed jaw undercut 15°; the other is a loose clamp bar
// pushed in by two 1/4-20 knobs through the side wall.
//
// Render one part:   openscad -D 'part="body"' -o body.stl saddle.scad
// Parts: assembly, body, clamp_bar

part = "assembly";

include <../hd17.scad>

// ---------------------------------------------------------------- dovetail
vx_base  = 44;      // Vixen bar width at the bottom (42-44 in the wild)
vx_h     = 15;
vx_angle = 15;      // side lean from vertical (12-15 in the wild)

// ---------------------------------------------------------------- saddle
saddle_len = 80;   // keeps the swept corners clear of the RA housing
floor_z  = 12;      // channel floor; M5 heads sink below it
jaw_h    = 10;
gap      = 0.5;     // fixed jaw to bar, at the floor
bar_w    = 7;       // clamp bar at the floor
travel   = 1.5;     // clamp bar to wall, room to release
wall_t   = 10;
fixed_t  = 9.5;     // fixed jaw at the floor

y_fixed = -vx_base/2 - gap;            // fixed jaw face, at the floor
y_bar   =  vx_base/2;                  // clamp bar face, at the floor
y_wall  =  y_bar + bar_w + travel;     // wall inner face
y_min   = y_fixed - fixed_t;
y_max   = y_wall + wall_t;

knob_xs = [-saddle_len/4, saddle_len/4];
knob_z  = floor_z + jaw_h/2;

// ---------------------------------------------------------------- helpers

// Prism under a face that leans `ang` from vertical, from y0 at z0 for height h.
// dir = +1 leans toward +y going up, -1 toward -y.
module lean(y0, z0, h, ang, dir, far) {
    dy = h*tan(ang);
    translate([-saddle_len/2 - e, 0, 0]) rotate([90, 0, 90]) linear_extrude(saddle_len + 2*e)
        polygon([[y0, z0], [y0 + dir*dy, z0 + h], [far, z0 + h], [far, z0]]);
}

// ---------------------------------------------------------------- parts

module body() {
    difference() {
        union() {
            translate([-saddle_len/2, y_min, 0]) cube([saddle_len, y_max - y_min, floor_z]);
            lean(y_fixed, floor_z, jaw_h, vx_angle, 1, y_min);              // fixed jaw
            translate([-saddle_len/2, y_wall, floor_z]) cube([saddle_len, wall_t, jaw_h]);  // clamp wall
        }
        // 6x M5 into the Dec output through the spacer, heads below the floor
        ring_of(6, hd_out_pcd) cbore_hole(5.5, 9.5, 5.5 + 0.5, floor_z);
        // ø10 dowel into the output's center bore, pressed in here
        translate([0, 0, -e]) cylinder(d = hd_out_pilot, h = 6 + e);
        // 1/4-20 clamp knobs
        for (x = knob_xs) translate([x, y_wall - e, knob_z]) rotate([-90, 0, 0]) hole(tap_14_20, wall_t);
    }
}

module clamp_bar() {
    difference() {
        lean(y_bar, floor_z, jaw_h, vx_angle, -1, y_bar + bar_w);
        // seats for the knob tips so the bar can't walk out
        for (x = knob_xs) translate([x, y_bar + bar_w + e, knob_z]) rotate([90, 0, 0]) cylinder(d = 6.5, h = 1.5);
    }
}

module vixen_bar(l = 200) {
    color("dimgray") translate([-l/2, 0, floor_z]) rotate([90, 0, 90]) linear_extrude(l)
        polygon([[-vx_base/2, 0], [vx_base/2, 0],
                 [vx_base/2 - vx_h*tan(vx_angle), vx_h], [-vx_base/2 + vx_h*tan(vx_angle), vx_h]]);
}

// ---------------------------------------------------------------- assembly

module saddle_assembly(bar = true) {
    color("lightsteelblue") body();
    color("tan") clamp_bar();
    if (bar) vixen_bar();
}

// Corner farthest from the Dec axis, for the RA clearance check in ../dec.
function saddle_reach() = norm([saddle_len/2, max(-y_min, y_max)]);

// ---------------------------------------------------------------- shop drawings
//
// Every machined feature in each part's own coordinates, for ../drawings.py
// (see ../base/base.scad for the views and feature kinds).  The body's
// datum is the fixed-jaw corner of its end profile; the dovetail runs along
// its length.  Lengths in notes are mm in braces and print in inches.

function rect(w, h) = [[0, 0], [w, 0], [w, h], [0, h]];

function drawing() =
let(W = y_max - y_min,
    jaw = y_fixed - y_min,                       // fixed jaw width at the floor
    lean_dy = jaw_h*tan(vx_angle),
    cy = -y_min,                                 // Dec axis, across the width
    bar_top = bar_w + lean_dy)
[
  ["Saddle body", 1, "1″ × 3″ 6061-T6511 flat bar, 3-1/2″ long", [W, saddle_len, floor_z + jaw_h], [
    ["front", "outline", [[0, 0], [W, 0], [W, floor_z + jaw_h], [y_wall - y_min, floor_z + jaw_h], [y_wall - y_min, floor_z],
                          [jaw, floor_z], [jaw + lean_dy, floor_z + jaw_h], [0, floor_z + jaw_h]]],
    ["front", "rect", jaw, floor_z, y_wall - y_min, floor_z + jaw_h,
     str("channel {", y_wall - y_fixed, "} wide × {", jaw_h, "} deep (floor {", floor_z, "} up)")],
    ["top", "outline", rect(W, saddle_len)],
    for (p = [for (i = [0:5]) [hd_out_pcd/2*cos(60*i), hd_out_pcd/2*sin(60*i)]])
        ["top", "hole", cy + p[1], saddle_len/2 + p[0], 5.5,
         str("Ø7/32 drill thru, cbore Ø3/8 × {6} deep from the channel floor (M5 into the Dec output, Ø{", hd_out_pcd, "} circle)")],
    ["bottom", "outline", rect(W, saddle_len)],
    ["bottom", "hole", cy, saddle_len/2, hd_out_pilot, "10 mm H7 ream × {6} deep (10 mm dowel into the Dec output)"],
    ["outer", "outline", rect(saddle_len, floor_z + jaw_h)],
    for (x = knob_xs) ["outer", "hole", x + saddle_len/2, knob_z, tap_14_20, "1/4-20 tap (#7 drill) thru the wall (clamp knobs)"],
    ["*", "note", str("The fixed jaw leans ", vx_angle, "° from vertical over the bar: {", jaw, "} from the edge at the floor, {", jaw + lean_dy, "} at the top.")],
    ["*", "note", "1. Square the block to 2.854 × 3.150 × 0.866 (width × length × height)."],
    ["*", "note", str("2. Mill the channel square first: {", y_wall - y_fixed, "} wide, leaving the floor {", floor_z, "} thick, the fixed jaw {", jaw, "} wide and the wall {", wall_t, "} wide.")],
    ["*", "note", "3. Undercut the fixed jaw: lay the body with its length along the table's Y axis, tilt the head 15°, and side-mill the jaw face so it leans over the channel. (Or set the body on a 15° angle block with the head square.) Cut the clamp bar's face in the same setup so the angles match, then re-tram the head."],
    ["*", "note", "4. Channel floor up, datum at its lower-left: drill and counterbore the six M5 holes on the 1.063″ circle (rotary table, or X/Y from the table). The heads must sit below the floor."],
    ["*", "note", "5. Bottom up: drill 25/64 and ream 10 mm × {6} deep at the center."],
    ["*", "note", "6. Wall face up (or the body on its side in the vise): drill #7 and tap the two 1/4-20 holes through the wall."],
  ]],
  ["Saddle clamp bar", 1, "1/2″ square 6061 bar", [bar_top, saddle_len, jaw_h], [
    ["front", "outline", [[lean_dy, 0], [bar_top, 0], [bar_top, jaw_h], [0, jaw_h]]],
    ["outer", "outline", rect(saddle_len, jaw_h)],
    for (x = knob_xs) ["outer", "hole", x + saddle_len/2, jaw_h/2, 6.5, "Ø{6.5} × {1.5} deep seats for the knob tips (on the back face)"],
    ["*", "note", "1. Square the 1/2″ bar to 3.150″ long and to the finished width and height."],
    ["*", "note", str("2. Mill the 15° face in the same setup as the body's fixed jaw: {", bar_w, "} wide at the bottom, {", bar_top, "} at the top.")],
    ["*", "note", "3. Back face up: the two shallow seats, lined up with the body's knob holes. Break all edges."],
  ]],
];

if (part == "drawing") echo(drawing = drawing());

if (part == "assembly")  saddle_assembly();
if (part == "body")      body();
if (part == "clamp_bar") clamp_bar();
