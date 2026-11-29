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

if (part == "assembly")  saddle_assembly();
if (part == "body")      body();
if (part == "clamp_bar") clamp_bar();
