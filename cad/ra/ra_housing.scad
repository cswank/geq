// Right ascension housing for a Harmonic Drive CSF-17-100-2UH, with a
// NEMA 17 coupled straight to the wave generator (100:1).
//
// Frame: Z is the RA axis, +Z toward the pole and the Dec housing.  z = 0
// is the underside of the gear plate, where the gear's case flange seats.
// The cheeks (±Y) carry the latitude pivot; the end walls are at ±X.
//
// Gear data and shared helpers are in ../hd17.scad.
//
// Render one part:   openscad -D 'part="adapter"' -o adapter.stl ra_housing.scad
// Parts: assembly, exploded, gear_plate, cheek, end_wall, bottom, adapter,
//        sleeve, spacer

part = "assembly";

include <../hd17.scad>

// ---------------------------------------------------------------- box
W        = 110;    // outside, square
cheek_t  = 12.7;   // 1/2" plate; the pivot thread needs the depth
end_t    = 10;
bottom_t = 12;
depth    = 95;     // gear plate underside -> bottom plate top

inner_x = W - 2*end_t;     // 90
inner_y = W - 2*cheek_t;   // 84.6, clears the 79 mm flange and 81 mm adapter

pivot_z = -50;     // latitude pivot, 1/2" shoulder bolt into 3/8-16
lock_xz = [25, -25];   // latitude lock bolt, 3/8-16, through the arc slot in the base upright

// screw positions
cheek_xs = [-35, 0, 35];             // along the cheeks' top and bottom edges
end_ys   = [-25, 25];                // along the end walls' top and bottom edges
corner_zs = [-20, -47.5, -75];       // cheek -> end wall

// latitude screw clevis on the -X end wall; designed in ../base
clevis_screws = [for (y = [-21.7, 21.7], dz = [-12, 12]) [y, pivot_z + dz]];

// For ../base, which pulls this file in with `use` (variables don't carry over).
function ra_half_w()   = W/2;
function ra_pivot_z()  = pivot_z;
function ra_lock_xz()  = lock_xz;
function ra_clevis_screws() = clevis_screws;
module ra_housing(x = 0) assembly(x);

// ---------------------------------------------------------------- drive
adapter_t   = 24;
motor_face  = -hd_flange_t - adapter_t;   // shaft tip lands ~11 mm inside the gear's input end
m3_cbore    = 3.5;
sleeve_len  = 20;

// ---------------------------------------------------------------- parts

module gear_plate() {
    difference() {
        translate([-W/2, -W/2, 0]) cube([W, W, gear_t]);
        hole(hd_body_d, gear_t);                                    // ø63 H7
        ring_of(6, hd_pcd, flange_thru_a0) hole(tap_8_32, 12);      // #8-32 from below
        // down into the walls
        for (s = [-1, 1], x = cheek_xs) translate([x, s*(W/2 - cheek_t/2), 0])
            cbore_hole(clr_8, 8, 4.5, gear_t);
        for (s = [-1, 1], y = end_ys) translate([s*(W/2 - end_t/2), y, 0])
            cbore_hole(clr_8, 8, 4.5, gear_t);
    }
}

module cheek(s = 1) {
    y0 = s > 0 ? inner_y/2 : -W/2;
    yc = s*(W/2 - cheek_t/2);
    difference() {
        translate([-W/2, y0, -depth]) cube([W, cheek_t, depth]);
        for (x = cheek_xs) {
            translate([x, yc, -12]) hole(tap_8_32, 12);                   // gear plate
            translate([x, yc, -depth]) hole(tap_8_32, 12);                // bottom
        }
        // into the end walls, counterbored from outside
        for (x = [-1, 1], z = corner_zs) translate([x*(W/2 - end_t/2), s*inner_y/2, z])
            rotate([-s*90, 0, 0]) cbore_hole(clr_8, 8, 4.5, cheek_t);
        // latitude pivot
        translate([0, s*inner_y/2, pivot_z]) rotate([-s*90, 0, 0]) hole(tap_38_16, cheek_t);
        translate([lock_xz[0], s*inner_y/2, lock_xz[1]]) rotate([-s*90, 0, 0]) hole(tap_38_16, cheek_t);
    }
}

module end_wall(s = 1, cable = false, clevis = false) {
    x0 = s > 0 ? inner_x/2 : -W/2;
    xc = s*(W/2 - end_t/2);
    difference() {
        translate([x0, -inner_y/2, -depth]) cube([end_t, inner_y, depth]);
        for (y = end_ys) {
            translate([xc, y, -12]) hole(tap_8_32, 12);
            translate([xc, y, -depth]) hole(tap_8_32, 12);
        }
        for (t = [-1, 1], z = corner_zs) translate([xc, t*inner_y/2, z])
            rotate([t*90, 0, 0]) hole(tap_8_32, 12);
        if (cable) translate([x0, 0, -depth + 12]) rotate([0, 90, 0]) hole(16, end_t);
        // latitude screw clevis (../base), #10-24 from inside
        if (clevis) for (p = clevis_screws) translate([x0, p[0], p[1]]) rotate([0, 90, 0]) hole(clr_10, end_t);
    }
}

module bottom() {
    difference() {
        translate([-W/2, -W/2, -depth - bottom_t]) cube([W, W, bottom_t]);
        translate([0, 0, -depth]) mirror([0, 0, 1]) {
            for (s = [-1, 1], x = cheek_xs) translate([x, s*(W/2 - cheek_t/2), 0])
                cbore_hole(clr_8, 8, 4.5, bottom_t);
            for (s = [-1, 1], y = end_ys) translate([s*(W/2 - end_t/2), y, 0])
                cbore_hole(clr_8, 8, 4.5, bottom_t);
        }
    }
}

// Motor adapter: pilots on the ø48 spigot and bolts to the gear's tapped
// M4 holes; the motor's ø22 boss pilots in the bottom.  The pilots face
// opposite ways: cut the ø48 side, flip, indicate it true, cut the ø22.
module adapter() {
    translate([0, 0, -hd_flange_t]) difference() {
        translate([0, 0, -adapter_t]) cylinder(d = pilot_disk_d, h = adapter_t);
        pilot_disk_cuts(adapter_t);
        translate([0, 0, -adapter_t]) {
            hole(16, adapter_t);                                          // shaft and sleeve
            hole(nema_boss, 2.5);                                         // ø22 H7
        }
        // M3 into the motor, heads sunk in the floor of the spigot pocket
        for (u = [-1, 1], v = [-1, 1]) translate([u*nema_holes/2, v*nema_holes/2, -adapter_t])
            cbore_hole(3.4, 6, m3_cbore, adapter_t - pilot_recess);
    }
}

// 5 mm motor shaft -> 8 mm wave generator bore.  Drill and ream in one
// setup from 8 mm h6 rod; Loctite 641 onto the motor shaft.
module sleeve() {
    translate([0, 0, motor_face + nema_shaft - sleeve_len]) difference() {
        cylinder(d = hd_wg_bore, h = sleeve_len);
        hole(5, sleeve_len);
    }
}

// ---------------------------------------------------------------- assembly

module assembly(x = 0) {
    color("lightsteelblue") translate([0, 0, x]) gear_plate();
    color("silver") { translate([0, x, 0]) cheek(1); translate([0, -x, 0]) cheek(-1); }
    color("silver") { translate([x, 0, 0]) end_wall(1); translate([-x, 0, 0]) end_wall(-1, cable = true, clevis = true); }
    color("lightsteelblue") translate([0, 0, -x]) bottom();
    translate([0, 0, x]) {
        hd17();
        color("tan") translate([0, 0, hd_out_z + x/2]) spacer();
    }
    translate([0, 0, -x/2]) {
        color("tan") adapter();
        color("white") sleeve();
        translate([0, 0, motor_face - x/2]) nema17();
    }
}

if (part == "assembly") assembly();
if (part == "exploded") assembly(30);
if (part == "gear_plate") gear_plate();
if (part == "cheek")      cheek(1);
if (part == "end_wall")   end_wall(-1, cable = true, clevis = true);
if (part == "bottom")     bottom();
if (part == "adapter")    adapter();
if (part == "sleeve")     sleeve();
if (part == "spacer")     spacer();
