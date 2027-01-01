// Declination housing for a Harmonic Drive CSF-17-100-2UH.
//
// Frame: +X is the Dec axis toward the saddle, Z is up from the bottom of
// the base plate (the RA output flange is below, at z < 0).  x = 0 is the
// inner face of the gear plate, where the gear's case flange seats.
//
// Gear data and shared helpers are in ../hd17.scad.
//
// Render one part:   openscad -D 'part="carrier"' -o carrier.stl dec_housing.scad
// Parts: assembly, exploded, xray, gear_plate, cw_plate, side, base, carrier,
//        spacer, shaft

part = "assembly";

include <../hd17.scad>
use <../saddle/saddle.scad>

// ---------------------------------------------------------------- box
W          = 104;   // outside width (Y)
side_t     = 10;
base_t     = 12;
cw_t       = 16;    // counterweight plate, carries the 5/8-11 shaft thread
inner_len  = 74;    // gear plate inner face -> cw plate inner face
axis_z     = 54;    // Dec axis height above base bottom
gear_h     = 104;
side_h     = 100;
cw_h       = 124;

inner_w = W - 2*side_t;          // 84, clears the 79 mm flange and carrier

tap_58_11 = 13.49;   // 17/32 drill
cw_d      = 19.05;   // 3/4" counterweight shaft
cw_len    = 203.2;   // 8" overall, including the threaded end
cw_thread = cw_t;    // 5/8-11 end, as long as the plate is thick
ra_x    = -inner_len/2;          // RA axis position on the base plate

// ---------------------------------------------------------------- drive
carrier_t = 27;
brg_d = 22; brg_w = 7; brg_gap = 2;   // 2x 608-2RS

belt_c     = 44.15; // 20T/60T GT2 on a 172 mm closed belt; the slots take 168 to 176
shaft_end  = -73;   // input shaft's far end, 1 mm off the counterweight plate
belt_x     = shaft_end + 4.75;   // belt centerplane: the 60T's flat end is flush with the shaft's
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
            at_angles(flange_thru, hd_pcd) hole(tap_8_32, 12);            // #8-32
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
        // counterweight shaft, 5/8-11 through
        translate([-inner_len - cw_t, 0, axis_z]) rotate([0, 90, 0]) hole(tap_58_11, cw_t);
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
    len = -shaft_end - (hd_input_len - 9);   // ~9 mm into the wave generator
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
        // 60T: 40.4 over the flanges, 18 long, hub (about 25) toward the gear
        translate([shaft_end, 0, axis_z]) rotate([0, 90, 0]) difference() {
            union() {
                cylinder(d = 37.5, h = 9.5);
                for (z = [0, 8.25]) translate([0, 0, z]) cylinder(d = 40.4, h = 1.25);
                cylinder(d = 25, h = 18);
            }
            translate([0, 0, -e]) cylinder(d = hd_wg_bore, h = 18 + 2*e);
        }
        // 20T, McMaster 3684N12: 15 OD, 16 long, 15 hub toward the motor, in the boss slot
        translate([belt_x, 0, motor_z]) rotate([0, 90, 0]) {
            translate([0, 0, -3.5]) cylinder(d = 12.2, h = 7);
            translate([0, 0, 3.5]) cylinder(d = 15, h = 1.2);
            translate([0, 0, -11.3]) cylinder(d = 15, h = 7.8);
        }
    }
    color("orange") translate([belt_x, 0, 0]) hull() {
        translate([0, 0, axis_z]) rotate([0, 90, 0]) cylinder(d = 39.5, h = 6, center = true);
        translate([0, 0, motor_z]) rotate([0, 90, 0]) cylinder(d = 14, h = 6, center = true);
    }
}

module cw_shaft() {
    color("silver") translate([-inner_len - cw_t, 0, axis_z]) rotate([0, -90, 0])
        cylinder(d = cw_d, h = cw_len - cw_thread);
}

// ---------------------------------------------------------------- shop drawings
//
// Every machined feature in each part's own coordinates, for ../drawings.py
// (see ../base/base.scad for the views and feature kinds; "outer"/"inner"
// are a plate's two faces, each as seen from that side).  Lengths in notes
// are mm in braces and print in inches.

function rect(w, h) = [[0, 0], [w, 0], [w, h], [0, h]];
function circ(d, n = 72) = [for (i = [0:n-1]) [d/2*cos(360*i/n), d/2*sin(360*i/n)]];
CB8  = "Ø0.177 (#16 drill) thru, cbore Ø5/16 × {4.5} deep for #8 SHCS";
CB10 = "Ø7/32 drill thru, cbore Ø3/8 × {5.5} deep for #10 SHCS";
T832 = function(d) str("#8-32 tap (#29 drill) × {", d, "} deep");
T1024 = function(d) str("#10-24 tap (#25 drill) × {", d, "} deep");

function drawing() =
let(h = W/2,
    sy = h - side_t/2,                              // side-plate screw line
    zs = [25, 55, 85],
    xs = [-15, ra_x, -inner_len + 15],
    ring = function(pcd, a0) [for (i = [0:5]) let(a = a0 + 60*i) [pcd/2*cos(a), pcd/2*sin(a)]],
    at = function(as, pcd) [for (a = as) [pcd/2*cos(a), pcd/2*sin(a)]],
    // a part on the Dec axis: local (r cos a, r sin a) is world (Y, Z - axis_z)
    shaft_len = -shaft_end - (hd_input_len - 9))
[
  ["Gear plate", 1, "1″ × 5″ 6061-T6511 flat bar, 5″ long, faced to 0.866″", [W, gear_h, gear_t], [
    ["outer", "outline", rect(W, gear_h)],
    ["outer", "hole", h, axis_z, hd_body_d, "Ø{63.000}–{63.030} bore thru (63 H7: the gear's case fit)"],
    for (y = [-20, 20]) ["outer", "hole", h + y, base_t/2, clr_10, str(CB10, " (into the base plate)")],
    for (s = [-1, 1], z = zs) ["outer", "hole", h + s*sy, z, clr_8, str(CB8, " (into the side plates)")],
    ["inner", "outline", rect(W, gear_h)],
    for (p = at(flange_thru, hd_pcd)) ["inner", "hole", h - p[0], axis_z + p[1], tap_8_32,
                                            str(T832(12), " (gear flange screws, Ø{", hd_pcd, "} circle)")],
    ["*", "note", "Bore the Ø{63} H7 bore and face the inner face in the same setup: square within {0.015}."],
    ["*", "note", "The bore is {54} up from the bottom edge, not centered: the plate is taller than the axis height doubled."],
    ["*", "note", "1. Square to 4.094 × 4.094 in the vise. Face the outer side, flip, and face the inner side to 0.866″, keeping the faces parallel. Mark which edge is the bottom: the bore is off center."],
    ["*", "note", "2. Outer face up, datum at its lower-left: drill and counterbore B (#10) and C (#8). Center drill the bore center (A, 2.047, 2.126) and drill a 1/2″ pilot through it."],
    ["*", "note", "3. Bore the gear seat true: chuck the plate in the lathe's 4-jaw with the jaws reversed, the gear face (the inner face) toward the tailstock, and indicate the pilot hole to run true. Take a light facing cut across that face, then bore to Ø{63.000}–{63.030} with a boring bar, leaving {0.1} for two finishing passes and measuring with a bore gauge. Facing and boring in one setup is what makes the bore square to the face. If the plate won't chuck, use a boring head on the mill and fly-cut that face without unclamping."],
    ["*", "note", "4. Back on the mill, inner face up (datum per the inner view): drill #29 and tap the eight #8-32 holes D, {12} deep, on the 2.795″ circle around the bore, 15° either side of each diagonal; the rotary table is easiest."],
  ]],
  ["Counterweight / motor plate", 1, "3/4″ × 5″ 6061-T6511 flat bar, 4-1/2″ long, faced to 0.630″", [W, cw_h, cw_t], [
    ["outer", "outline", rect(W, cw_h)],
    ["outer", "hole", h, axis_z, tap_58_11, "5/8-11 tap (17/32 drill) thru (counterweight shaft)"],
    ["outer", "slot", h, motor_z - 2.5, h, motor_z + 2.5, nema_boss + 2,
     "{24} wide slot, {5} travel, thru (motor boss; slide the motor up to tension the belt)"],
    for (u = [-1, 1], v = [-1, 1]) ["outer", "slot", h + u*nema_holes/2, motor_z + v*nema_holes/2 - 2.5,
        h + u*nema_holes/2, motor_z + v*nema_holes/2 + 2.5, 3.4, "{3.4} wide slots, {5} travel, thru (M3 motor screws, 9/64 end mill)"],
    for (y = [-20, 20]) ["outer", "hole", h + y, base_t/2, clr_10, str(CB10, " (into the base plate)")],
    for (s = [-1, 1], z = zs) ["outer", "hole", h + s*sy, z, clr_8, str(CB8, " (into the side plates)")],
    ["*", "note", "The motor bolts to this outer face; its M3 screws go in from inside the box."],
    ["*", "note", "Slots B and C are centered on the 172 mm belt (McMaster 7947K725). The 20T pulley goes on the motor shaft with its hub toward the motor, inside slot B; tighten its set screw before the motor goes on."],
    ["*", "note", "1. Square to 4.094 × 4.882 and face to 0.630″."],
    ["*", "note", "2. Outer face up, datum at its lower-left: spot, drill 17/32 and tap A 5/8-11 through. Start the tap in the mill to keep it square, then finish by hand."],
    ["*", "note", "3. Motor boss slot B: drill a 7/8″ hole at each end center, then mill out between them to the 0.945″ width with a 1/2″ end mill."],
    ["*", "note", "4. M3 slots C: with a 9/64 end mill, plunge at one end of each and feed {5} along it, in light depth passes."],
    ["*", "note", "5. Drill and counterbore D (#10) and E (#8)."],
  ]],
  ["Side plate", 2, "1/2″ × 5″ 6061-T6511 flat bar, 3-1/4″ long each, faced to 0.394″", [inner_len, side_t, side_h], [
    ["outer", "outline", rect(inner_len, side_h)],
    for (x = xs) ["outer", "hole", x + inner_len, base_t/2, clr_10, str(CB10, " from the outside face (into the base plate)")],
    ["side", "outline", rect(side_t, side_h)],
    for (z = zs) ["side", "hole", side_t/2, z, tap_8_32, str(T832(10), ", both ends (gear plate and counterweight plate)")],
    ["*", "note", "The two side plates are identical."],
    ["*", "note", "1. Square both to 2.913 × 3.937 and face to 0.394″."],
    ["*", "note", "2. Outer face up: drill and counterbore the three A holes (#10)."],
    ["*", "note", "3. Stand each plate on its end (against a parallel; it's tall) and drill and tap the three B holes {10} deep; turn it over for the other end."],
  ]],
  ["Base plate", 1, "1/2″ × 5″ 6061-T6511 flat bar, 3-1/2″ long, faced to 0.472″", [inner_len, inner_w, base_t], [
    ["top", "outline", rect(inner_len, inner_w)],
    for (p = ring(hd_out_pcd, 0)) ["top", "hole", ra_x + inner_len + p[0], inner_w/2 + p[1], 5.5,
        str("Ø7/32 drill thru, cbore Ø3/8 × {5.5} deep from the top (M5 into the RA output, Ø{", hd_out_pcd, "} circle)")],
    ["top", "hole", ra_x + inner_len, inner_w/2, hd_out_pilot, "10 mm H7 ream thru (10 mm dowel into the RA output)"],
    ["front", "outline", rect(inner_len, base_t)],
    for (x = xs) ["front", "hole", x + inner_len, base_t/2, tap_10_24, str(T1024(12), ", both long edges (side plates)")],
    ["side", "outline", rect(inner_w, base_t)],
    for (y = [-20, 20]) ["side", "hole", y + inner_w/2, base_t/2, tap_10_24, str(T1024(12), ", both ends (gear and counterweight plates)")],
    ["*", "note", "The RA axis is at the plate's center; bolt this plate to the RA output before building the box on it."],
    ["*", "note", "1. Square to 2.913 × 3.307 and face to 0.472″."],
    ["*", "note", "2. Top up, datum at its lower-left: spot, drill 25/64 and ream B (10 mm) through at the RA axis."],
    ["*", "note", "3. The six A holes on the 1.063″ circle around B: drill 7/32 through and counterbore 3/8 × {5.5} from the top. The rotary table centered on B is easiest."],
    ["*", "note", "4. Stand the plate on each edge in turn and drill and tap the edge holes: C on both long edges, D on both ends."],
  ]],
  ["Bearing carrier (datum at center)", 1, "3-1/4″ 6061 round, 2″ long", [pilot_disk_d, pilot_disk_d, carrier_t], [
    ["top", "outline", circ(pilot_disk_d)],
    ["top", "hole", 0, 0, hd_spigot_d, str("Ø{48.000}–{48.025} pocket × {", pilot_recess, "} deep (48 H7: the gear's input spigot; the depth clears its hub)")],
    ["top", "hole", 0, 0, brg_d, str("Ø{22.000}–{22.021} bore × {", 2*brg_w + brg_gap, "} deep below the pocket floor (22 H7: two 608 bearings)")],
    ["top", "hole", 0, 0, 14, str("Ø9/16 thru the {", carrier_t - pilot_recess - 2*brg_w - brg_gap, "} lip (shaft clearance)")],
    for (p = at(flange_thru, hd_pcd)) ["top", "hole", p[0], p[1], 7.5, "Ø{7.5} × {4.5} deep pockets (clear the gear plate's #8 screw heads)"],
    for (p = at(flange_tapped, hd_pcd)) ["top", "hole", p[0], p[1], 4.5, "Ø0.177 (#16 drill) thru, M4 into the gear flange"],
    ["front", "outline", rect(pilot_disk_d, carrier_t)],
    ["front", "hole", pilot_disk_d/2, carrier_t - hd_set_h, access_d, "Ø{5} (#9 drill) through this wall into the pocket (hex key to the hub's set screws)"],
    ["bottom", "outline", circ(pilot_disk_d)],
    for (p = at(flange_tapped, hd_pcd)) ["bottom", "hole", p[0], -p[1], 7.5, "cbore Ø{7.5} × {4.5} deep for the M4 heads"],
    ["*", "note", "Lathe, one setup from the flange side: face, turn the OD, bore the Ø{48} pocket, then the Ø{22} bore, leaving a lip at the far end.  All three must run true to each other."],
    ["*", "note", "Press the 608s in from the pocket side against the lip, with a {2} spacer between them; a little Loctite 609 on the outer races only, kept off the seals. It takes heat to get them out again."],
    ["*", "note", str("1. Lathe, one setup from the flange side: face, turn the OD to Ø3.189, bore the Ø{48} pocket A {", pilot_recess, "} deep, then the Ø{22} bore B down to {", pilot_recess + 2*brg_w + brg_gap, "} from the face, leaving a lip, then drill C (9/16) through the lip. Measure both bores with a bore gauge.")],
    ["*", "note", str("2. Flip onto soft jaws and face to {", carrier_t, "} long.")],
    ["*", "note", "3. Mill, flange side up, centered: the eight D pockets and four E holes (#16 through)."],
    ["*", "note", "4. Bearing side up: clock an E hole and counterbore the four holes for the M4 heads."],
    ["*", "note", "5. Stand it on edge in a V-block with the wide gap between two D pockets up (the front view), and drill the access hole into the pocket. Deburr inside."],
  ]],
  ["Input shaft", 1, "8 mm h6 drill rod or linear shaft", [shaft_len, hd_wg_bore, hd_wg_bore], [
    ["front", "outline", rect(shaft_len, hd_wg_bore)],
    ["front", "rect", 0, hd_wg_bore - 0.7, 12, hd_wg_bore, "D-flat {0.7} deep × {12} long at the gear end (wave generator set screw)"],
    ["*", "note", str("Cut to {", shaft_len, "}.  The 60T pulley goes on the far end, hub toward the gear and its flat end flush with the end of the shaft, {1} off the counterweight plate. The shaft collar goes against the inner bearing.")],
    ["*", "note", str("1. Cut the 8 mm rod a little long, face both ends to {", shaft_len, "} in the lathe, and chamfer them.")],
    ["*", "note", "2. Hold it in a V-block in the vise and mill the D-flat A, {0.7} deep × {12} long."],
  ]],
  ["Counterweight shaft", 1, "3/4″ 12L14 steel rod, 9″ long", [cw_len, cw_d, cw_d], [
    ["front", "outline", [[0, (cw_d - 15.875)/2], [cw_thread, (cw_d - 15.875)/2], [cw_thread, 0], [cw_len, 0],
                          [cw_len, cw_d], [cw_thread, cw_d], [cw_thread, (cw_d + 15.875)/2], [0, (cw_d + 15.875)/2]]],
    ["front", "rect", 0, (cw_d - 15.875)/2, cw_thread, (cw_d + 15.875)/2,
     str("turn to Ø5/8 × {", cw_thread, "} long and thread 5/8-11 (die); square shoulder")],
    ["side", "outline", circ(cw_d)],
    ["side", "hole", 0, 0, tap_14_20, "1/4-20 tap (#7 drill) × 1/2″ deep in the free end (safety stop screw and fender washer)"],
    ["*", "note", "Loctite 242 on the thread; tighten the shoulder against the counterweight plate."],
    ["*", "note", "12L14 rusts quickly: oil or wax it when it's done. It contains some lead, so wash your hands after machining it."],
    ["*", "note", "1. Lathe, rod in the 3-jaw: face, then turn the end to Ø5/8 for {16}, with a square shoulder (a small undercut at the shoulder helps the nut seat)."],
    ["*", "note", "2. Thread 5/8-11 with a die, started square from the tailstock with a die holder. Check the fit in the counterweight plate."],
    ["*", "note", "3. Flip, face to 8.000″ overall, center drill, drill #7 and tap the 1/4-20 hole B 1/2″ deep from the tailstock. Chamfer both ends."],
  ]],
];

if (part == "drawing") echo(drawing = drawing());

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

// For ../mount.scad, which pulls this file in with `use`: the assembly with
// the saddle turned `dec` degrees about the Dec axis, and without the spacer
// under the base (the RA assembly draws that one).
function dec_ra_x() = ra_x;
module dec_housing(dec = 0) {
    color("lightsteelblue") { gear_plate(); cw_plate(); }
    color("silver") { side(1); side(-1); base(); }
    color("tan") carrier();
    color("white") shaft();
    color("tan") translate([hd_out_z, 0, axis_z]) rotate([0, 90, 0]) spacer();
    gear_unit();
    pulleys();
    motor();
    cw_shaft();
    translate([hd_out_z + spacer_t, 0, 0]) on_axis() rotate([0, 0, dec]) saddle_assembly();
}

// See-through housing: the plates ghosted, the drive train solid.
//   openscad -D 'part="xray"' dec_housing.scad
module xray() {
    %gear_plate(); %cw_plate(); %side(1); %side(-1); %base();
    gear_unit();
    color("tan") carrier();
    color("white") shaft();
    pulleys();
    motor();
    cw_shaft();
    color("tan") translate([hd_out_z, 0, axis_z]) rotate([0, 90, 0]) spacer();
    translate([hd_out_z + spacer_t, 0, 0]) on_axis() saddle_assembly(bar = false);
}

// Saddle corners sweep below the Dec base when pointed down; the RA gear
// plate is spacer_t + (hd_out_z - ra_gear_t) below it.
echo(str("saddle clearance over the RA housing: ", axis_z - saddle_reach() + spacer_t + hd_out_z - ra_gear_t, " mm"));

if (part == "assembly")   assembly();
if (part == "exploded")   assembly(40);
if (part == "xray")       xray();
if (part == "gear_plate") gear_plate();
if (part == "cw_plate")   cw_plate();
if (part == "side")       side(1);
if (part == "base")       base();
if (part == "carrier")    carrier();
if (part == "spacer")     spacer();
if (part == "shaft")      shaft();
