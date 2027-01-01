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
// Parts: assembly, exploded, xray, gear_plate, cheek, end_wall, bottom, adapter,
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
module ra_housing_xray() xray();

// #8-32 hole depths, full diameter: the screw's reach plus the 4 or so tapered
// threads on a plug tap, plus a little.
tap_gear   = 13.97;  // 0.55": 5/8" screws reach 0.31" past the gear's flange
tap_top    = 17.78;  // 0.70": 1-1/4" screws reach 0.49" through the 0.94" gear plate
tap_bottom = 15.75;  // 0.62": 3/4" screws reach 0.46"
tap_end    = 14.73;  // 0.58": 3/4" screws reach 0.43"

// The gear goes in turned 45: the first C holes (at flange_thru) came out on a
// 70.2 circle instead of 71, so a second set sits between them.
gear_turn  = 45;
c_angles   = [15, 75, 105, 165, 195, 255, 285, 345];   // flange_thru + gear_turn
heel_h     = 24.257; // 0.955", heel blocks: 0.005" to 0.030" over the plate
old_c_pcd  = 70.23;  // 2.765", measured
old_c_deep = 12.2;   // 0.48"

// ---------------------------------------------------------------- drive
adapter_t   = 17;
motor_face  = -hd_flange_t - adapter_t;   // shaft tip lands ~13 mm inside the hub
m3_cbore    = 3.5;
m3_cbore_d  = 6.35;  // 1/4" end mill; the M3 heads are 5.5
head_cbore_d = 7.94; // 5/16" end mill: #8 head pockets and M4 counterbores
sleeve_len  = 20;

// ---------------------------------------------------------------- parts

module gear_plate() {
    difference() {
        translate([-W/2, -W/2, 0]) cube([W, W, ra_gear_t]);
        hole(hd_body_d, ra_gear_t);                                    // ø63 H7
        at_angles(c_angles, hd_pcd) hole(tap_8_32, tap_gear);          // #8-32 from below
        at_angles(flange_thru, old_c_pcd) hole(tap_8_32, old_c_deep);  // not used
        // down into the walls
        for (s = [-1, 1], x = cheek_xs) translate([x, s*(W/2 - cheek_t/2), 0])
            cbore_hole(clr_8, 8, 4.5, ra_gear_t);
        for (s = [-1, 1], y = end_ys) translate([s*(W/2 - end_t/2), y, 0])
            cbore_hole(clr_8, 8, 4.5, ra_gear_t);
    }
}

module cheek(s = 1) {
    y0 = s > 0 ? inner_y/2 : -W/2;
    yc = s*(W/2 - cheek_t/2);
    difference() {
        translate([-W/2, y0, -depth]) cube([W, cheek_t, depth]);
        for (x = cheek_xs) {
            translate([x, yc, -tap_top]) hole(tap_8_32, tap_top);                   // gear plate
            translate([x, yc, -depth]) hole(tap_8_32, tap_bottom);                // bottom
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
            translate([xc, y, -tap_top]) hole(tap_8_32, tap_top);
            translate([xc, y, -depth]) hole(tap_8_32, tap_bottom);
        }
        for (t = [-1, 1], z = corner_zs) translate([xc, t*inner_y/2, z])
            rotate([t*90, 0, 0]) hole(tap_8_32, tap_end);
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

// Motor adapter: pilots on the gear's low ø48 spigot and bolts to the gear's tapped
// M4 holes; the motor's ø22 boss pilots in the bottom.  The pilots face
// opposite ways: cut the ø48 side, the OD and the shaft bore in one setup,
// flip, indicate the OD or the shaft bore, cut the ø22.  The pocket is deeper
// than the spigot to clear the wave generator's hub.
module adapter() {
    translate([0, 0, -hd_flange_t]) difference() {
        translate([0, 0, -adapter_t]) cylinder(d = pilot_disk_d, h = adapter_t);
        pilot_disk_cuts(adapter_t, head_cbore_d);
        translate([0, 0, -adapter_t]) {
            hole(16, adapter_t);                                          // shaft and sleeve
            hole(nema_boss, 2.5);                                         // ø22 H7
        }
        // M3 into the motor, heads sunk in the floor of the spigot pocket.
        // The counterbores run down from the gear face: the heads reach past
        // the pocket wall, so each one leaves a 1.1 mm scallop in it.
        for (u = [-1, 1], v = [-1, 1]) translate([u*nema_holes/2, v*nema_holes/2, -adapter_t])
            cbore_hole(3.4, m3_cbore_d, pilot_recess + m3_cbore, adapter_t);
    }
}

// 5 mm motor shaft -> 8 mm wave generator bore.  Drill and ream in one
// setup from brass round; Loctite 609 onto the motor shaft.
module sleeve() {
    translate([0, 0, motor_face + nema_shaft - sleeve_len]) difference() {
        cylinder(d = hd_wg_bore, h = sleeve_len);
        hole(5, sleeve_len);
    }
}

// ---------------------------------------------------------------- shop drawings
//
// Every machined feature in each part's own coordinates, for ../drawings.py
// (see the matching section in ../base/base.scad for the views and feature
// kinds).  Square parts have their datum at a corner; round ones at center.
// Lengths in notes are mm in braces and print in inches.

function rect(w, h) = [[0, 0], [w, 0], [w, h], [0, h]];
function circ(d, n = 72) = [for (i = [0:n-1]) [d/2*cos(360*i/n), d/2*sin(360*i/n)]];
CB8   = "Ø0.177 (#16 drill) thru, cbore Ø5/16 × {4.5} deep for #8 SHCS";
function t832(d, turns) = str("#8-32 tap, ", turns, " turns (#29 drill × {", d, "} deep)");
TAP_HOW = "Tapping: turns are for a plug tap, counted from when it first bites. Its first 4 or so threads are tapered, so it has to go past where the screw ends. If it goes firm early, back out and clear the chips; don't force it.";

// Indexing notes for a 90:1 rotary table (4° per handle turn).
INDEX_HOW = "Rotary table (90:1, 4° a turn), 16- or 20-hole circle: 1/2 turn = 8 or 10 spaces, 1/4 turn = 4 or 5. Count spaces, not holes. Always turn the same way, and lock the table before each cut.";

function drawing() =
let(h = W/2,
    cy = h - cheek_t/2,                                // cheek screw line
    wall_pts = concat([for (x = cheek_xs, s = [-1, 1]) [x, s*cy]], [for (s = [-1, 1], y = end_ys) [s*(h - end_t/2), y]]),
    at = function(as, pcd) [for (a = as) [pcd/2*cos(a), pcd/2*sin(a)]],
    ring = function(pcd, a0) [for (i = [0:5]) let(a = a0 + 60*i) [pcd/2*cos(a), pcd/2*sin(a)]],
    ew = function(south) [str("End wall (", south ? "south: cable and clevis B" : "north", ")"), 1,
        "1/2″ × 5″ 6061-T6511 flat bar, faced to 0.394″", [inner_y, end_t, depth], concat([
        ["front", "outline", rect(inner_y, depth)],
        ["top", "outline", rect(inner_y, end_t)],
        for (y = end_ys) ["top", "hole", y + inner_y/2, end_t/2, tap_8_32, str(t832(tap_top, 20), " (gear plate, 1-1/4″ screws)")],
        ["bottom", "outline", rect(inner_y, end_t)],
        for (y = end_ys) ["bottom", "hole", y + inner_y/2, end_t/2, tap_8_32, str(t832(tap_bottom, 19), " (bottom plate, 3/4″ screws)")],
        ["side", "outline", rect(end_t, depth)],
        for (z = corner_zs) ["side", "hole", end_t/2, z + depth, tap_8_32, str(t832(tap_end, 18), ", both ends (side plates, 3/4″ screws)")],
        ["*", "note", "1. Square to 3.331 × 3.740 and face both sides equally to 0.394″."],
        ["*", "note", "2. Stand on its bottom edge in the vise: drill and tap the two A holes in the top edge. Flip end for end for the B holes in the bottom edge."],
        ["*", "note", "3. Stand it on each end in turn (clamp it against a parallel or angle plate, it's tall) and drill and tap the three C holes in that end."],
        ["*", "note", TAP_HOW],
        ], south ? [
        ["front", "hole", inner_y/2, 12, 16, "Ø5/8 drill thru (motor cable; fit a grommet)"],
        for (p = clevis_screws) ["front", "hole", p[0] + inner_y/2, p[1] + depth, clr_10,
                                 "Ø7/32 drill thru (#10-24 SHCS from inside into clevis B)"],
        ["*", "note", "Clevis B (base drawings) bolts to the outside face; screws go in from inside the housing."],
        ] : [])])
[
  ["Gear plate", 1, "1″ × 5″ 6061-T6511 flat bar", [W, W, ra_gear_t], [
    ["top", "outline", rect(W, W)],
    ["top", "hole", h, h, hd_body_d, "Ø{63.000}–{63.030} bore thru (63 H7: the gear's case fit)"],
    for (p = wall_pts) ["top", "hole", p[0] + h, p[1] + h, clr_8, str(CB8, " (into the walls)")],
    ["bottom", "outline", rect(W, W)],
    for (p = at(c_angles, hd_pcd)) ["bottom", "hole", p[0] + h, h - p[1], tap_8_32,
                                            str(t832(tap_gear, 15), " (gear flange, 5/8″ screws, on a Ø{", hd_pcd, "} circle)")],
    for (p = at(flange_thru, old_c_pcd)) ["bottom", "hole", p[0] + h, h - p[1], tap_8_32,
                                            str("NOT USED: the first C holes, too close to center (Ø{", old_c_pcd, "} circle). Leave them empty.")],
    ["*", "note", "As made: the first eight C holes, now D1–D8, came out on a 2.765″ circle instead of 2.795″ and don't fit the gear. The C holes here are a second set between them, so the gear, adapter and motor go in turned 45°. The plate and walls don't turn."],
    ["*", "note", "The underside, where the flange seats, sets the gear square. It has to be flat and free of burrs: the gear must not rock on it."],
    ["*", "note", "The plate is 0.94″ thick as made. The gear's center output face must stand above the top. The screws into the walls are #8-32 × 1-1/4″."],
    ["*", "note", "1. Square to 4.331 × 4.331 in the vise. As made it is 0.94″ thick; the exact thickness doesn't matter, but both faces have to be flat and parallel."],
    ["*", "note", "2. Top up, datum at its lower-left: drill #16 and counterbore B1–B10. Center drill the bore center (A) and drill a 1/2″ pilot through it."],
    ["*", "note", "3. Bore the gear seat true: chuck the plate in the lathe's 4-jaw with the jaws reversed, the gear face (the one the flange seats on) toward the tailstock, and indicate the pilot hole to run true. If that face isn't flat, skim it out to at least 3.3″ diameter. Then bore to Ø{63.000}–{63.030} with a boring bar, leaving {0.1} for two finishing passes and measuring with a bore gauge. If the plate won't chuck, use a boring head on the mill."],
    ["*", "note", "As made: the bore is 2.547″ (2.480″ was intended), about 0.035″ clear all around the gear. The gear face still sets it square and the C screws hold it. Only about 0.04″ is left between the C threads and the bore: use a sharp drill, clear chips often while tapping, and check the thin side for bulging or cracks."],
    ["*", "note", "As made, at assembly: center the gear with three equal 0.034″ shims in the gap, tighten the eight flange screws to 30 in-lb (not 40) in a star pattern over two or three passes, then pull the shims."],
    ["*", "note", "4. Center the 6″ rotary table under the spindle by its own center hole and lock X and Y. Set the plate on it underside up and put two step clamps on just snug, at the middle of opposite sides, with heel blocks (sheet 9) under their back ends. Have a second pair ready for step 8. The bolts go outside the plate, 2.38″ from center. Keep the clamps' tips at least 1.60″ from center, off the gear seat. See the setup sketch."],
    ["*", "note", "5. Put the center finder in bore A and tap the plate until it's centered; leave X and Y alone. Tighten both clamps a little at a time and check with the finder again."],
    ["*", "note", "6. Turn the table until a plate edge is parallel to X and call that 0°. Move X {35.5} (13 turns + 0.098″) and lock it."],
    ["*", "note", "7. Drill the eight C holes #29, {13.97} deep, and tap them #8-32, 15 turns. They're on a Ø{71} circle, 15° either side of the plate's two center lines. Do the four that are clear of the clamps first (step 8). Leave about 1-3/4″ of drill out of the chuck, and raise it above the bolts before each turn of the table."],
    ["*", "note", "8. The drill chuck hits a clamp at the other four. Put a second pair of clamps on the two open sides and tighten them before taking the first pair off, so the plate can't move. Then do the other four."],
    ["*", "note", INDEX_HOW],
    ["*", "note", "Indexing C (X {35.5} from center), clamps on the 0° and 180° sides: 75°, 105°, 255°, 285° = 18-3/4, 26-1/4, 63-3/4, 71-1/4 turns from 0°. Swap the clamps, keep turning the same way: 15°, 165°, 195°, 345° = 93-3/4, 131-1/4, 138-3/4, 176-1/4 turns, counted on from 0°."],
    ["*", "note", "If you move out in Y instead of X, the groups trade places: 3-3/4, 41-1/4, 48-3/4, 86-1/4 turns first, then 108-3/4, 116-1/4, 153-3/4, 161-1/4."],
    ["*", "note", "Before drilling, spot two opposite holes (75° and 255°) and measure between them: 2.792″–2.798″. Spot the rest of that group, then check the four against the gear's plain flange holes, with the gear turned 45°."],
    ["*", "note", TAP_HOW],
    ["*", "note", "Check each C hole with a 5/8″ screw by hand, without the gear: it should go in at least 11 turns."],
  ]],
  ["Side plate (cheek)", 2, "1/2″ × 5″ 6061-T6511 flat bar", [W, cheek_t, depth], [
    ["front", "outline", rect(W, depth)],
    ["front", "hole", h, pivot_z + depth, tap_38_16, "3/8-16 tap (5/16 drill) thru (latitude pivot shoulder bolt)"],
    ["front", "hole", lock_xz[0] + h, lock_xz[1] + depth, tap_38_16, "3/8-16 tap (5/16 drill) thru (latitude lock bolt)"],
    for (x = [-1, 1], z = corner_zs) ["front", "hole", x*(h - end_t/2) + h, z + depth, clr_8,
                                       str(CB8, " from the outside face (into the end walls)")],
    ["top", "outline", rect(W, cheek_t)],
    for (x = cheek_xs) ["top", "hole", x + h, cheek_t/2, tap_8_32, str(t832(tap_top, 20), " (gear plate, 1-1/4″ screws)")],
    ["bottom", "outline", rect(W, cheek_t)],
    for (x = cheek_xs) ["bottom", "hole", x + h, cheek_t/2, tap_8_32, str(t832(tap_bottom, 19), " (bottom plate, 3/4″ screws)")],
    ["*", "note", "Make a mirrored pair: the lock hole is toward the north (+X) end on both, so counterbore one plate from this face and the other from the opposite face."],
    ["*", "note", "1. Square both plates to 4.331 × 3.740. The 1/2″ faces stay as they are."],
    ["*", "note", "2. Face up, datum at its lower-left: spot, drill 5/16 and tap A and B 3/8-16 through. Start each tap in the mill so it goes in square."],
    ["*", "note", "3. Drill the C holes #16 through on both plates. Counterbore them on one plate from this face; turn the other plate around left to right and counterbore it from the other face (the C pattern is symmetric, so the same positions work)."],
    ["*", "note", "4. Stand each plate on its bottom edge in the vise and drill and tap the D holes in the top edge; flip end for end and do the E holes in the bottom edge."],
    ["*", "note", TAP_HOW],
  ]],
  ew(false),
  ew(true),
  ["Bottom plate", 1, "1/2″ × 5″ 6061-T6511 flat bar, faced to 0.472″", [W, W, bottom_t], [
    ["bottom", "outline", rect(W, W)],
    for (p = wall_pts) ["bottom", "hole", p[0] + h, h - p[1], clr_8, str(CB8, " from the bottom (into the walls)")],
    ["*", "note", "1. Square to 4.331 × 4.331 and face to 0.472″."],
    ["*", "note", "2. Bottom face up: drill #16 and counterbore the ten A holes, {4.5} deep."],
  ]],
  ["Motor adapter (datum at center)", 1, "3-1/4″ 6061 round", [pilot_disk_d, pilot_disk_d, adapter_t], [
    ["top", "outline", circ(pilot_disk_d)],
    ["top", "hole", 0, 0, hd_spigot_d, str("Ø{48.000}–{48.025} pocket × {", pilot_recess, "} deep (48 H7: the gear's input spigot; the depth clears its hub)")],
    ["top", "hole", 0, 0, 16, "Ø5/8 drill thru, then bore true, Ø0.640 max (shaft and sleeve)"],
    for (p = at(flange_thru, hd_pcd)) ["top", "hole", p[0], p[1], head_cbore_d, "Ø5/16″ × {4.5} deep pockets (clear the gear plate's #8 screw heads)"],
    for (p = at(flange_tapped, hd_pcd)) ["top", "hole", p[0], p[1], 4.5, "Ø0.177 (#16 drill) thru, M4 into the gear flange"],
    for (u = [-1, 1], v = [-1, 1]) ["top", "hole", u*nema_holes/2, v*nema_holes/2, 3.4,
        str("Ø0.136 (#29 drill) thru, cbore Ø{", m3_cbore_d, "} × {", pilot_recess + m3_cbore, "} deep from the gear face (M3 into the motor)")],
    ["front", "outline", rect(pilot_disk_d, adapter_t)],
    ["front", "hole", pilot_disk_d/2, adapter_t - hd_set_h, access_d, "Ø{5} (#9 drill) through this wall into the pocket (hex key to the hub's set screws)"],
    ["bottom", "outline", circ(pilot_disk_d)],
    ["bottom", "hole", 0, 0, nema_boss, "Ø{22.000}–{22.021} pocket × {2.5} deep (22 H7: the NEMA 17 boss)"],
    for (p = at(flange_tapped, hd_pcd)) ["bottom", "hole", p[0], -p[1], head_cbore_d, "cbore Ø5/16″ × {4.5} deep for the M4 heads"],
    ["*", "note", "Lathe: cut the gear face, OD, Ø{48} pocket A and bore B in one setup, so they all run true to each other. After the flip A faces the chuck; the OD or B stands in for it."],
    ["*", "note", "The gear's flange has four groups of holes, 90° apart: an M4 hole with a Ø5/16″ pocket 15° either side of it, all on a Ø{71} circle."],
    ["*", "note", str("1. Lathe, 3-jaw, gear side out, all without unchucking: face; turn the OD to Ø3.189 for a little over {", adapter_t, "} of length; bore pocket A to {48.000}–{48.025}, {", pilot_recess, "} deep; drill B 5/8 through, then bore it lightly so it runs true (clearance only, up to Ø0.640 is fine). Saw or part off a little long.")],
    ["*", "note", str("2. Flip into the 4-jaw, motor side out, shim under the jaws, with the gear face seated flat on the jaw steps or parallels. Indicate the exposed OD or bore B to under {0.01} TIR. Face to {", adapter_t, "} long and bore the Ø{22} pocket for the motor boss to {22.000}–{22.021}, {2.5} deep.")],
    ["*", "note", str("3. Mill, gear side up, centered under the spindle or on the rotary table: the eight C pockets (center-cutting 5/16″ end mill, {4.5} deep), the four D holes (#16 through) and the four E holes. Plunge the E counterbores with a center-cutting 1/4″ end mill, {", pilot_recess + m3_cbore, "} deep from the gear face; they cut four shallow scallops in the pocket wall so the M3 heads can get in.")],
    ["*", "note", "4. Motor side up: clock a D hole under the spindle and counterbore the four holes for the M4 heads with the same 5/16″ end mill, {4.5} deep."],
    ["*", "note", "5. Stand it on edge in a V-block with the wide gap between two C pockets up (the front view), and drill the access hole into the pocket. Deburr inside."],
    ["*", "note", INDEX_HOW],
    ["*", "note", "Indexing C (X {35.5} from center): C at 30°, 60°, 120°, 150°, 210°, 240°, 300°, 330° = 7-1/2, 15, 30, 37-1/2, 52-1/2, 60, 75, 82-1/2 turns from 0°. 90 turns comes back to 0°."],
    ["*", "note", str("Indexing D (X {35.5}) and E (X {", nema_holes/sqrt(2), "}): 45°, 135°, 225°, 315° = 11-1/4, 33-3/4, 56-1/4, 78-3/4 turns from 0°. The access hole F is at 270°, in a wide gap between C pockets.")],
  ]],
  ["Shaft sleeve (datum at center)", 1, "3/8″ or larger brass round (360)", [hd_wg_bore, hd_wg_bore, sleeve_len], [
    ["top", "outline", circ(hd_wg_bore)],
    ["top", "hole", 0, 0, 5, str("5 mm H7 ream thru (5 mm reamer, 0.1969″–0.1973″; fits the motor shaft), {", sleeve_len, "} long")],
    ["*", "note", "Turn the OD, drill and ream without unchucking, so the bore runs true to the OD."],
    ["*", "note", "OD: 0.3146″–0.3150″ (8 mm h6). Use the gear's hub as the gauge: it should slide in by hand with no wobble."],
    ["*", "note", "1. Lathe: chuck the brass with about 1.1″ sticking out. Face, center drill, drill #12 (0.189″; 3/16″ also works) about {25} deep, holding the drill back so it doesn't grab, and ream 5 mm. Turn the OD for a little over {20}, with light cuts at the end."],
    ["*", "note", "2. Try the motor shaft in the bore before parting: it should slide in by hand with no wobble. Part off at {20} and break the edges."],
    ["*", "note", "3. Dry fit the sleeve on the motor shaft and in the gear's hub. File two flats, a few thousandths deep, where the hub's set screws land, so burrs can't lock it in the hub. Clean the shaft and bore with acetone and let them dry."],
    ["*", "note", str("4. Motor standing shaft up, so none runs into its bearing: a thin ring of Loctite 609 around the upper half of the shaft and a little in the bore. Twist the sleeve on until its end is flush with the shaft's tip, {", nema_shaft - sleeve_len, "} off the motor face with a {", nema_shaft, "} shaft. Wipe off the extra at once.")],
    ["*", "note", "5. Leave it 24 hours before loading it. Treat the joint as permanent: the heat to undo it could damage the motor. Tighten the hub's two set screws on the flats, snug, not hard."],
  ]],
  ["Output spacer (datum at center)", 2, "1-3/4″ 6061 round", [hd_out_face_d, hd_out_face_d, spacer_t], [
    ["top", "outline", circ(hd_out_face_d)],
    ["top", "hole", 0, 0, hd_out_pilot + 0.2, "Ø{10.2} thru, 13/32 drill (locating dowel passes through)"],
    for (p = ring(hd_out_pcd, 0)) ["top", "hole", p[0], p[1], 5.5, str("Ø7/32 drill thru (M5 into the gear output, Ø{", hd_out_pcd, "} circle)")],
    ["*", "note", "One under the RA output (Dec base plate), one under the Dec output (saddle).  Faces parallel within {0.01}."],
    ["*", "note", "1. Lathe: face, turn to Ø1.496, and drill or bore A to Ø{10.2}. Part off a little over {5}; repeat for the second spacer."],
    ["*", "note", "2. Face each to {5} on soft jaws so both faces are parallel."],
    ["*", "note", "3. Rotary table or X/Y: the six B holes (7/32 through) on the 1.063″ circle."],
  ]],
  // shop fixture, not part of the mount: holds up the back ends of the step
  // clamps for the gear plate's C holes (setup_gear_plate.py draws the setup)
  ["Heel block (shop fixture)", 4, "3/8″ × 1″ steel or 6061 flat bar", [25.4, 9.525, heel_h], [
    ["front", "outline", rect(25.4, heel_h)],
    ["top", "outline", rect(25.4, 9.525)],
    ["*", "note", "Goes under the back end of each step clamp when drilling the gear plate's C holes. See the setup sketch."],
    ["*", "note", "The 0.955″ height is the one that matters: slightly taller than the gear plate, and all four blocks the same."],
    ["*", "note", "Measure your finished gear plate first. Make the blocks 0.005″ to 0.030″ taller than it is thick."],
    ["*", "note", "1. Saw four pieces a little over 0.955″ long. Mill both ends square, with the blocks side by side in the vise so they match."],
    ["*", "note", "2. Break the edges."],
  ]],
];

if (part == "drawing") echo(drawing = drawing());

// ---------------------------------------------------------------- assembly

// See-through housing: the walls ghosted, the drive train solid.
//   openscad -D 'part="xray"' ra_housing.scad
module xray() {
    %gear_plate();
    %cheek(1); %cheek(-1); %end_wall(1); %end_wall(-1, cable = true, clevis = true);
    %bottom();
    rotate(gear_turn) {
        hd17();
        color("tan") { translate([0, 0, hd_out_z]) spacer(); adapter(); }
        color("white") sleeve();
        translate([0, 0, motor_face]) nema17();
    }
}

module assembly(x = 0) {
    color("lightsteelblue") translate([0, 0, x]) gear_plate();
    color("silver") { translate([0, x, 0]) cheek(1); translate([0, -x, 0]) cheek(-1); }
    color("silver") { translate([x, 0, 0]) end_wall(1); translate([-x, 0, 0]) end_wall(-1, cable = true, clevis = true); }
    color("lightsteelblue") translate([0, 0, -x]) bottom();
    translate([0, 0, x]) rotate(gear_turn) {
        hd17();
        color("tan") translate([0, 0, hd_out_z + x/2]) spacer();
    }
    translate([0, 0, -x/2]) rotate(gear_turn) {
        color("tan") adapter();
        color("white") sleeve();
        translate([0, 0, motor_face - x/2]) nema17();
    }
}

if (part == "assembly") assembly();
if (part == "xray") xray();
if (part == "exploded") assembly(30);
if (part == "gear_plate") gear_plate();
if (part == "cheek")      cheek(1);
if (part == "end_wall")   end_wall(-1, cable = true, clevis = true);
if (part == "bottom")     bottom();
if (part == "adapter")    adapter();
if (part == "sleeve")     sleeve();
if (part == "spacer")     spacer();
