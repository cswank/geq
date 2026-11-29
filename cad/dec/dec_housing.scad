// Declination housing for a Harmonic Drive CSF-17-100-2UH.
//
// Frame: +X is the Dec axis toward the saddle, Z is up from the bottom of
// the base plate (the RA output flange is below, at z < 0).  x = 0 is the
// inner face of the gear plate, where the gear's case flange seats.
//
// Gear data and shared helpers are in ../hd17.scad.
//
// Render one part:   openscad -D 'part="carrier"' -o carrier.stl dec_housing.scad
// Parts: assembly, exploded, gear_plate, cw_plate, side, base, carrier,
//        spacer, shaft

part = "assembly";

include <../hd17.scad>
use <../saddle/saddle.scad>

// ---------------------------------------------------------------- box
W          = 104;   // outside width (Y)
side_t     = 10;
base_t     = 12;
cw_t       = 16;    // counterweight plate, carries the M16 shaft thread
inner_len  = 74;    // gear plate inner face -> cw plate inner face
axis_z     = 54;    // Dec axis height above base bottom
gear_h     = 104;
side_h     = 100;
cw_h       = 124;

inner_w = W - 2*side_t;          // 84, clears the 79 mm flange and carrier
ra_x    = -inner_len/2;          // RA axis position on the base plate

// ---------------------------------------------------------------- drive
carrier_t = 30;
brg_d = 22; brg_w = 7; brg_gap = 2;   // 2x 608-2RS

belt_c     = 43.1;  // 20T/60T GT2 on a 170 mm closed belt
belt_x     = -70;   // belt centerplane
motor_z    = axis_z + belt_c;

// ---------------------------------------------------------------- helpers

// along +X, centered on the Dec axis
module on_axis() { translate([0, 0, axis_z]) rotate([0, 90, 0]) rotate([0, 0, 90]) children(); }

// ---------------------------------------------------------------- parts

module gear_plate() {
    difference() {
        translate([0, -W/2, 0]) cube([gear_t, W, gear_h]);
        on_axis() {
            hole(hd_body_d, gear_t);                                    // ø63 H7
            ring_of(6, hd_pcd, flange_thru_a0) hole(tap_8_32, 12);        // #8-32
        }
        // to base plate end: 2x #10-24
        for (y = [-20, 20]) translate([0, y, base_t/2]) rotate([0, 90, 0])
            cbore_hole(clr_10, 9.5, 5.5, gear_t);
        // to side plates: 3x #8-32 each side
        for (s = [-1, 1], z = [25, 55, 85]) translate([0, s*(W/2 - side_t/2), z])
            rotate([0, 90, 0]) cbore_hole(clr_8, 8, 4.5, gear_t);
    }
}

module cw_plate() {
    difference() {
        translate([-inner_len - cw_t, -W/2, 0]) cube([cw_t, W, cw_h]);
        // counterweight shaft, M16x2 through
        translate([-inner_len - cw_t, 0, axis_z]) rotate([0, 90, 0]) hole(14, cw_t);
        // motor: slotted boss and screws for belt tension
        translate([-inner_len - cw_t, 0, motor_z]) rotate([0, 90, 0]) {
            hull() for (dz = [-2.5, 2.5]) translate([dz, 0, 0]) hole(nema_boss + 2, cw_t);
            for (u = [-1, 1], v = [-1, 1])
                hull() for (dz = [-2.5, 2.5]) translate([u*nema_holes/2 + dz, v*nema_holes/2, 0]) hole(3.4, cw_t);
        }
        for (y = [-20, 20]) translate([-inner_len, y, base_t/2]) rotate([0, -90, 0])
            cbore_hole(clr_10, 9.5, 5.5, cw_t);
        for (s = [-1, 1], z = [25, 55, 85]) translate([-inner_len, s*(W/2 - side_t/2), z])
            rotate([0, -90, 0]) cbore_hole(clr_8, 8, 4.5, cw_t);
    }
}

module side(s = 1) {
    difference() {
        translate([-inner_len, s > 0 ? inner_w/2 : -W/2, 0]) cube([inner_len, side_t, side_h]);
        // #8-32 tapped into each end edge
        for (z = [25, 55, 85]) {
            translate([0, s*(W/2 - side_t/2), z]) rotate([0, -90, 0]) hole(tap_8_32, 10);
            translate([-inner_len, s*(W/2 - side_t/2), z]) rotate([0, 90, 0]) hole(tap_8_32, 10);
        }
        // to base plate edge: 3x #10-24
        for (x = [-15, ra_x, -inner_len + 15]) translate([x, s*inner_w/2, base_t/2])
            rotate([-s*90, 0, 0]) cbore_hole(clr_10, 9.5, 5.5, side_t);
    }
}

module base() {
    difference() {
        translate([-inner_len, -inner_w/2, 0]) cube([inner_len, inner_w, base_t]);
        // RA output: 6x M5 counterbored from the top, ø10 dowel in the center
        translate([ra_x, 0, 0]) {
            ring_of(6, hd_out_pcd) cbore_hole(5.5, 9.5, 5.5, base_t);
            hole(hd_out_pilot, base_t);
        }
        // #10-24 tapped into end and side edges
        for (y = [-20, 20]) {
            translate([0, y, base_t/2]) rotate([0, -90, 0]) hole(tap_10_24, 12);
            translate([-inner_len, y, base_t/2]) rotate([0, 90, 0]) hole(tap_10_24, 12);
        }
        for (s = [-1, 1], x = [-15, ra_x, -inner_len + 15])
            translate([x, s*inner_w/2, base_t/2]) rotate([s*90, 0, 0]) hole(tap_10_24, 12);
    }
}

// Bearing carrier: pilots on the ø48 spigot and bolts to the gear's tapped
// M4 holes, so the input shaft runs true to the wave generator.  Every
// diameter is cut from the flange side in one lathe setup.
module carrier() {
    translate([-hd_flange_t, 0, 0]) on_axis() difference() {
        translate([0, 0, -carrier_t]) cylinder(d = pilot_disk_d, h = carrier_t);
        pilot_disk_cuts(carrier_t);
        translate([0, 0, -pilot_recess - 2*brg_w - brg_gap])
            cylinder(d = brg_d, h = 2*brg_w + brg_gap + e);                     // ø22 H7
        translate([0, 0, -carrier_t]) hole(14, carrier_t);
    }
}

module shaft() {
    len = -belt_x + 3 - (hd_input_len - 9);   // ~9 mm into the wave generator
    translate([-(hd_input_len - 9), 0, 0]) on_axis() mirror([0, 0, 1]) difference() {
        cylinder(d = hd_wg_bore, h = len);
        translate([hd_wg_bore/2 - 0.7, -5, -e]) cube([2, 10, 12]);           // D flat
    }
}

// ---------------------------------------------------------------- reference parts

module gear_unit() { on_axis() hd17(); }

module motor() { translate([-inner_len - cw_t, 0, motor_z]) rotate([0, 90, 0]) rotate([0, 0, 90]) nema17(40); }

module pulleys() {
    color("gold") {
        translate([belt_x, 0, axis_z]) rotate([0, 90, 0]) cylinder(d = 38.2, h = 7, center = true);
        translate([belt_x, 0, motor_z]) rotate([0, 90, 0]) cylinder(d = 12.7, h = 7, center = true);
    }
    color("orange") translate([belt_x, 0, 0]) hull() {
        translate([0, 0, axis_z]) rotate([0, 90, 0]) cylinder(d = 39.5, h = 6, center = true);
        translate([0, 0, motor_z]) rotate([0, 90, 0]) cylinder(d = 14, h = 6, center = true);
    }
}

module cw_shaft() {
    color("silver") translate([-inner_len - cw_t, 0, axis_z]) rotate([0, -90, 0])
        cylinder(d = 19.05, h = 200);
}

// ---------------------------------------------------------------- assembly

module assembly(x = 0) {
    color("lightsteelblue") gear_plate();
    color("lightsteelblue") translate([-x, 0, 0]) cw_plate();
    color("silver") translate([0, x, 0]) side(1);
    color("silver") translate([0, -x, 0]) side(-1);
    color("silver") translate([0, 0, -x]) base();
    color("tan") translate([-x/2, 0, 0]) carrier();
    color("white") shaft();
    color("tan") translate([hd_body_len + hd_out_proud + x/2, 0, axis_z])
        rotate([0, 90, 0]) spacer();
    color("tan") translate([ra_x, 0, -spacer_t - x]) spacer();
    gear_unit();
    pulleys();
    translate([-x, 0, 0]) { motor(); cw_shaft(); }
    translate([hd_out_z + spacer_t + 1.5*x, 0, 0]) on_axis() saddle_assembly();
}

// Saddle corners sweep below the Dec base when pointed down; the RA gear
// plate is spacer_t + (hd_out_z - gear_t) below it.
echo(str("saddle clearance over the RA housing: ", axis_z - saddle_reach() + spacer_t + hd_out_z - gear_t, " mm"));

if (part == "assembly")   assembly();
if (part == "exploded")   assembly(40);
if (part == "gear_plate") gear_plate();
if (part == "cw_plate")   cw_plate();
if (part == "side")       side(1);
if (part == "base")       base();
if (part == "carrier")    carrier();
if (part == "spacer")     spacer();
if (part == "shaft")      shaft();
