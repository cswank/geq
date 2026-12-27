// Base and latitude wedge for the RA housing.
//
// Frame: X north, Z up, origin on the top of the base plate directly
// below the latitude pivot.  The RA housing (../ra) hangs between two
// uprights on 1/2" shoulder bolts and tilts about Y.
//
// Latitude is set by a 3/8-16 screw between a swivel block on the base (A)
// and a nut block on a clevis bolted to the RA housing's south end wall
// (B), then locked by a 3/8-16 bolt through an arc slot in each upright.
// Azimuth turns on a 1/2" pin in the tripod adapter, is set by two
// opposing 1/4-20 screws against a second pin, and is locked by two 5/16-18
// bolts through arc slots.  The adapter bolts to a Meade field tripod
// (8" head, three 5/16-18 holes, 1/2-13 tension rod).
//
// Render one part:   openscad -D 'part="upright"' -o upright.stl base.scad
// Show a latitude:   openscad -D 'lat=55' -o view.png base.scad
// Parts: assembly, exploded, xray, base_plate, upright, clevis_a, swivel_a, clevis_b, nut_b,
//        az_block, adapter

part = "assembly";
lat  = 40;                         // latitude shown in the assembly

include <../hd17.scad>
use <../ra/ra_housing.scad>
use <../electronics/enclosure.scad>

lat_min = 25;
lat_max = 55;
lat_mid = (lat_min + lat_max)/2;

// ---------------------------------------------------------------- RA interface
ra_w2 = ra_half_w();                      // 55
ra_pz = ra_pivot_z();                     // -50
lock  = ra_lock_xz() - [0, ra_pz];        // lock bolt, RA (x, z) relative to the pivot

// RA (x, z) about the pivot -> world (X, Z) about the pivot
function tilt(p, l) = let(t = 90 - l) [p[0]*cos(t) + p[1]*sin(t), -p[0]*sin(t) + p[1]*cos(t)];

// ---------------------------------------------------------------- wedge
pivot_h   = 86;      // pivot above the base plate; the housing's low corner clears by ~7 mm
pivot_gap = 0.25;    // per side; tightening the pivot bolts pulls the uprights in to clamp
up_t      = 19.05;   // 3/4" plate
up_y0     = ra_w2 + pivot_gap;
up_x      = [-65, 55];
up_h      = pivot_h + 30;
up_screw_x = [-50, -5, 40];

base_t  = 19.05;     // 3/4" plate
base_x  = [-172, 112];
base_w2 = up_y0 + up_t;

// ---------------------------------------------------------------- latitude screw
b_local   = [-80, 0];    // nut block pin, RA (x, z) relative to the pivot
strut_mid = 130;         // A -> B at mid latitude; A sits on the tangent there
rod_len   = 203.2;       // 3/8-16 x 8" fully threaded hex bolt
rod_tail  = 40;          // bolt head -> A pin (head, jam nuts, washers)

function B(l) = tilt(b_local, l) + [0, pivot_h];
A = B(lat_mid) + strut_mid*[-cos(lat_mid), -sin(lat_mid)];
function strut_len(l) = norm(B(l) - A);
function strut_ang(l) = let(d = B(l) - A) atan2(d[0], d[1]);

clev_w2 = 27.7;          // clevis outside half-width
slot_w2 = 15.7;          // clevis B's slot half-width; nut block B is 30 wide
slot_a_w2 = 19.304;      // clevis A's: milled 1.520" by mistake, both walls 0.330"
swivel_w  = 37.211;      // 1.465": swivel block A, longer to suit, same clearance
pin_d   = 6.35;          // 1/4" shoulder bolts, #10-24 thread, ream 1/4"

// ---------------------------------------------------------------- azimuth
az_x     = 40;           // azimuth center = tripod center, under the mount's center of mass
az_pin_x = 100;          // adjust pin in the adapter, 60 mm out
az_pin_d = 9.525;        // 3/8" dowel
az_pin_l = 57.15;        // 2-1/4"
hold_r   = 70;           // 5/16-18 hold-down bolts, ±35° either side of north
hold_a   = 35;
az_sweep = 8;            // ± degrees of azimuth the slots allow (the screws allow ±7)

adapter_t  = 25.4;       // 1" plate
adapter_af = 203.2;      // octagon across flats: the 8" × 8" piece as cut, so its edges need no milling
tripod_pcd = 129.5;      // head has 6 holes at 60°, measured 4.837" inner /
                         // 5.362" outer edges (5/16-18, test-fitted).  We use 3.
tripod_a0  = 60;         // clocking; clears the pins and hold-downs.  The
                         // 6-fold pattern lets the adapter sit with north
                         // toward a leg
tap_516_18 = 6.53;       // F drill
clr_516    = 8.4;        // 5/16" clearance
tap_12_13  = 10.72;      // 27/64" drill

// ---------------------------------------------------------------- helpers

module along_y(d, l) { rotate([90, 0, 0]) cylinder(d = d, h = l, center = true); }

// Slot along an arc about c (XY plane), through a plate whose top is z = 0.
module arc_slot(c, r, a0, a1, w, t, n = 8) {
    for (i = [0:n-1]) hull() for (a = [a0 + i*(a1 - a0)/n, a0 + (i + 1)*(a1 - a0)/n])
        translate([c[0] + r*cos(a), c[1] + r*sin(a), -t]) hole(w, t);
}

module place_ra(l) {
    translate([0, 0, pivot_h]) rotate([0, 90 - l, 0]) translate([0, 0, -ra_pz]) children();
}

// ---------------------------------------------------------------- parts

module base_plate() {
    difference() {
        translate([base_x[0], -base_w2, -base_t]) cube([base_x[1] - base_x[0], 2*base_w2, base_t]);
        // 1/4-20 up into the uprights and clevis A, the azimuth block
        for (s = [-1, 1], x = up_screw_x) translate([x, s*(up_y0 + up_t/2), 0])
            mirror([0, 0, 1]) cbore_hole(clr_14, 11.1, 6.6, base_t);
        for (x = [-8, 8], y = [-21.7, 21.7]) translate([A[0] + x, y, 0])
            mirror([0, 0, 1]) cbore_hole(clr_14, 11.1, 6.6, base_t);
        for (y = [-19, 19]) translate([az_pin_x, y, 0])
            mirror([0, 0, 1]) cbore_hole(clr_14, 11.1, 6.6, base_t);
        // azimuth pivot pin, 1/2" ream (slip)
        translate([az_x, 0, -base_t]) hole(12.7, base_t);
        // workholding: bolts the plate down for machining; hidden under clevis A
        translate([A[0], 0, -base_t]) hole(11.1, base_t);
        // hold-down slots
        for (s = [-1, 1]) arc_slot([az_x, 0], hold_r, s*hold_a - az_sweep, s*hold_a + az_sweep, clr_516, base_t);
        // electronics enclosure hangers (../electronics), #4-40 blind from below
        for (p = hanger_holes()) translate([p[0], p[1], -base_t]) hole(2.26, 10);
        // azimuth pin clearance, ±7° of travel
        translate([az_pin_x - 6, -13, -base_t - e]) cube([12, 26, base_t + 2*e]);
    }
}

// Latitude lock slot in the uprights: [radius, start angle, end angle] about
// the pivot, covering lat_min..lat_max plus 3° each way.
function lock_slot() =
    let(angs = [for (l = [lat_min, lat_max]) let(p = tilt(lock, l)) atan2(p[1], p[0])])
    [norm(lock), min(angs) - 3, max(angs) + 3];

module upright(s = 1) {
    y0 = s > 0 ? up_y0 : -up_y0 - up_t;
    lock_r = lock_slot()[0];  a0 = lock_slot()[1];  a1 = lock_slot()[2];
    n  = 12;
    difference() {
        translate([up_x[0], y0, 0]) cube([up_x[1] - up_x[0], up_t, up_h]);
        translate([0, s*(up_y0 + up_t/2), pivot_h]) along_y(12.7, up_t + 1);        // 1/2" ream
        // lock slot, 3/8" bolt
        for (i = [0:n-1]) hull() for (a = [a0 + i*(a1 - a0)/n, a0 + (i + 1)*(a1 - a0)/n])
            translate([lock_r*cos(a), s*(up_y0 + up_t/2), pivot_h + lock_r*sin(a)]) along_y(10.3, up_t + 1);
        for (x = up_screw_x) translate([x, s*(up_y0 + up_t/2), 0]) hole(tap_14_20, 15);
    }
}

module clevis_a() {
    difference() {
        translate([A[0] - 15, -clev_w2, 0]) cube([30, 2*clev_w2, A[1] + 20]);
        translate([A[0] - 15 - e, -slot_a_w2, A[1] - 18]) cube([30 + 2*e, 2*slot_a_w2, 40]);
        translate([A[0], 0, A[1]]) along_y(pin_d, 2*clev_w2 + 1);
        for (x = [-8, 8], y = [-21.7, 21.7]) translate([A[0] + x, y, 0]) hole(tap_14_20, 15);
    }
}

// Rod passes through clear; jam nuts and thrust washers on both faces.
module swivel_a(l = lat) {
    translate([A[0], 0, A[1]]) rotate([0, strut_ang(l), 0]) difference() {
        cube([24, swivel_w, 24], center = true);
        cylinder(d = 10, h = 30, center = true);
        along_y(tap_10_24, swivel_w + 1);     // drilled through, tapped 1/2" from each end
    }
}

// On the RA housing's -X end wall, in RA coordinates; #10-24 from inside.
module clevis_b() {
    difference() {
        union() {
            translate([-ra_w2 - 10, -clev_w2, ra_pz - 20]) cube([10, 2*clev_w2, 40]);
            for (s = [-1, 1]) translate([-ra_w2 - 40, s > 0 ? slot_w2 : -clev_w2, ra_pz - 20])
                cube([30, clev_w2 - slot_w2, 40]);
        }
        translate([b_local[0], 0, ra_pz + b_local[1]]) along_y(pin_d, 2*clev_w2 + 1);
        for (p = ra_clevis_screws()) translate([-ra_w2, p[0], p[1]]) rotate([0, -90, 0]) hole(tap_10_24, 18);
    }
}

// Tapped 3/8-16 for the rod, in RA coordinates.
module nut_b(l = lat) {
    translate([b_local[0], 0, ra_pz + b_local[1]]) rotate([0, strut_ang(l) - (90 - l), 0]) difference() {
        cube([20, 30, 20], center = true);
        cylinder(d = tap_38_16, h = 30, center = true);
        along_y(tap_10_24, 31);     // through; the shoulder bolts' 3/8" threads end 0.7 mm short of the rod's
    }
}

module rod(l = lat) {
    color("silver") translate([A[0], 0, A[1]]) rotate([0, strut_ang(l), 0]) translate([0, 0, -rod_tail]) {
        cylinder(d = 9.5, h = rod_len);
        cylinder(d = 16, h = 6, $fn = 6);
    }
}

module az_block() {
    difference() {
        translate([az_pin_x - 10, -25, 0]) cube([20, 50, 30]);
        translate([az_pin_x - 10 - e, -13, -e]) cube([20 + 2*e, 26, 24 + e]);
        translate([az_pin_x, 0, 16]) along_y(tap_14_20, 51);                // opposing 1/4-20 screws
        for (y = [-19, 19]) translate([az_pin_x, y, 0]) hole(tap_14_20, 10);
    }
}

// Bolts to the tripod head; the tension rod threads in from below.
module adapter() {
    z0 = -base_t - adapter_t;
    translate([az_x, 0, 0]) difference() {
        translate([0, 0, z0]) rotate([0, 0, 22.5]) cylinder(d = adapter_af/cos(22.5), h = adapter_t, $fn = 8);
        translate([0, 0, z0]) hole(tap_12_13, 15);                               // 1/2-13 tension rod
        translate([0, 0, -base_t - 8]) cylinder(d = 12.7, h = 8 + e);            // 1/2" pivot pin, press
        translate([az_pin_x - az_x, 0, -base_t - 16]) cylinder(d = az_pin_d, h = 16 + e); // 3/8" reamed, pin pressed in
        for (s = [-1, 1]) rotate([0, 0, s*hold_a]) translate([hold_r, 0, -base_t - 15]) hole(tap_516_18, 15);
        ring_of(3, tripod_pcd, tripod_a0) translate([0, 0, z0])
            cbore_hole(clr_516, 13.5, 8.5, adapter_t);                          // 5/16-18 into the tripod head
    }
}

module az_pin() { color("silver") translate([az_pin_x, 0, -base_t - 16]) cylinder(d = az_pin_d, h = az_pin_l); }
module pivot_pin() { color("silver") translate([az_x, 0, -base_t - 8]) cylinder(d = 12.7, h = 25.4); }

// ---------------------------------------------------------------- shop drawings
//
// Every machined feature in each part's own coordinates, for drawings.py
// (openscad -D 'part="drawing"' echoes it).  Rectangular parts have their
// datum at a corner; the adapter's is its center.  Views:
//   top     u = x, v = y   (looking down -Z)
//   bottom  u = x, v = Y-y (the part flipped over its X axis)
//   front   u = x, v = z   (looking at the y = 0 face)
//   side    u = y, v = z   (looking at the x = 0 face)
// Coordinates are mm; drawings.py prints inches.  In notes, lengths in mm go
// in braces, e.g. "× {15} deep", and are printed in inches.
// Features: [view, "hole", u, v, dia, note]
//           [view, "arc", cu, cv, r, a0, a1, width, note]
//           [view, "rect", u0, v0, u1, v1, note]
//           [view, "outline", [[u, v], ...]]

function rect(w, h) = [[0, 0], [w, 0], [w, h], [0, h]];
CB14  = "Ø17/64 drill thru, cbore Ø7/16 × {6.6} deep for 1/4 SHCS";
T1420 = function(d) str("1/4-20 tap (#7 drill) × {", d, "} deep");
T1024 = function(d) str("#10-24 tap (#25 drill) × {", d, "} deep");

function drawing() =
let(bx = base_x[0], bw = 2*base_w2, bl = base_x[1] - base_x[0],
    flip = function(y) bw - (y + base_w2),         // base plate bottom view
    ls = lock_slot(),
    ca_h = A[1] + 20, ca_x = A[0] - 15,
    cb_pin = -b_local[0] - ra_w2)
[
  ["Base plate", 1, "3/4″ × 6″ 6061-T6511 flat bar, 12″ long", [bl, bw, base_t], [
    ["top", "outline", rect(bl, bw)],
    ["top", "hole", az_x - bx, base_w2, 12.7, "Ø1/2 ream thru (azimuth pivot dowel, slip fit)"],
    for (s = [-1, 1]) ["top", "arc", az_x - bx, base_w2, hold_r, s*hold_a - az_sweep, s*hold_a + az_sweep, 8.4,
                       "{8.4} wide slot thru (11/32 end mill), azimuth lock 5/16 SHCS"],
    ["top", "rect", az_pin_x - 6 - bx, base_w2 - 13, az_pin_x + 6 - bx, base_w2 + 13, "{12} × {26} pocket thru, azimuth pin clearance"],
    ["bottom", "outline", rect(bl, bw)],
    for (s = [-1, 1], x = up_screw_x) ["bottom", "hole", x - bx, flip(s*(up_y0 + up_t/2)), 6.7, str(CB14, " (uprights)")],
    for (x = [-8, 8], y = [-21.7, 21.7]) ["bottom", "hole", A[0] + x - bx, flip(y), 6.7, str(CB14, " (clevis A)")],
    for (y = [-19, 19]) ["bottom", "hole", az_pin_x - bx, flip(y), 6.7, str(CB14, " (azimuth block)")],
    for (p = hanger_holes()) ["bottom", "hole", p[0] - bx, flip(p[1]), 2.26, "#4-40 tap (#43 drill) × {10} deep (enclosure hangers)"],
    ["top", "hole", A[0] - bx, base_w2, 11.1, "Ø7/16 drill thru (workholding: bolts the plate down while machining; hidden under clevis A)"],
    ["*", "note", "1. Too big for the vise: clamp it to the mill table on three riser bars (equal height, see the first page) running across the width, centered 3.0″, 5.7″ and 9.35″ from the datum end; those lanes miss every through hole and slot. Put the plate's centerline over the table's center T-slot: steps 5–7 bolt it down through that slot, through three holes on the centerline. Check first that, with the spindle over that slot, Y travels at least 2.96″ each way. Four step clamps at the ends, each pad directly over a bar and clear of the long edges, shims under the pads. Indicate one long edge parallel to X before the final tightening (see the first page)."],
    ["*", "note", "2. Long edges, to 5.850″ wide, with the side of a 3/8″ end mill, feeding in X. Leave the clamps alone for this whole step: moving one can shift the plate a few thousandths even with the others tight, and the edges come out tapered. If one must move, indicate the edge again before the next pass. Both edges fit in one setup, but only just: the G0704 has 6.3″ of Y travel (63 turns) and this needs 6.225″. Place the plate before the final tightening: crank Y to its stop toward you and zero the dial; with the 0.200″ edge finder, the near (unmilled) edge should pick up at 0.050″ ±0.030″. Rough in 0.020–0.030″ passes and finish with 0.005″. Measure the width at both ends; they should match within 0.002″. The 3/4″ faces need no machining."],
    ["*", "note", "3. Same setup, top face up. Temporary X zero: mark a spot on the sawn left end wherever the clamps leave it clear (the sawn end isn't square, so step 6 must use the same spot), pick it up there with the edge finder, then move in by half the extra length, (measured length − 11.181″) ÷ 2 (a steel rule is close enough), and zero X. That's where the datum end will be. On the centerline (half the measured width from the datum edge): ream A without touching the clamps: crank to X 8.3465″ (83 turns + 46.5 divisions) and the centerline in Y, approaching both from the zeroing direction, and lock X and Y until the reamer is done. Center drill, 1/4 drill thru, 31/64 drill thru, then the 1/2 reamer (see Holes on the first page). The 1/2″ azimuth dowel should slide in by hand with no shake. A is the only one of the three whose position matters. The end clamps probably cover H and C. Move them one at a time, each with its support block so nothing sits under H or C, and tighten each before moving the next. Then spot and drill H, the 7/16 workholding hole near the left end, then C and F1, F2 from A (step 4). If the plate shifts a few thousandths doing this, it doesn't matter: H only has to land under clevis A (±0.020″ is fine) and C is clearance (±0.040″). H, A and C hold the plate down from here on, one near each end and one in the middle."],
    ["*", "note", "4. C pocket and the F1, F2 holes, same setup, located from A: they only have to be right relative to A (the azimuth pin and its block), and A has a stud through it in step 7, so do them now. Find A's center: a 1/2″ pin (the azimuth dowel) in a 1/2″ collet, lowered toward A; nudge X and Y until it slides in freely, lock both, raise the quill and zero both dials. (Or the edge finder inside the hole: touch opposite walls, zero halfway, in X and in Y.) X is toward the C end. C pocket (±0.010″; a 3/8″ end mill leaves the short ends rounded, which suits the round pin; no support block under it): drill out the middle first, center drill and 23/64 thru at X +2.3622, Y −0.324, 0 and +0.324; then the 3/8″ end mill (flutes at least 3/4″ long, about 2000 rpm, cutting fluid) at X +2.3135, feeding Y from −0.324 to +0.324, about 0.20″ deeper per pass on the quill fine feed (quill locked) until through; then the same at X +2.4109. Finish with one full-depth pass along each long wall, going clockwise around the inside seen from above (conventional inside a pocket). Clear chips between passes. Check with the calipers' inside jaws: about 0.47 × 1.02″. F1, F2: center drill and 17/64 thru at X +2.3622, Y ±0.748; counterbored from the bottom in step 7. Come to ±0.748 carefully from one direction: the counterbores end up about 0.017″ from C's walls."],
    ["*", "note", "5. Bolt it down. Unclamp. Cut three spacer blocks off the riser-bar stock, 3/4″ thick (1″ tall, 1″ × 3/4″ footprint), each with a 7/16 hole in the middle for a clamp stud. Set one under each of H, A and C, the 3/4″ side along X, over the center T-slot; they miss every through hole, and the C block stays inside the plate's end. Keep the three riser bars. Run studs from T-nuts up through H, A and C, with tape on the stud where it passes through A so the threads don't mark the reamed bore. Washers under 7/8″ across (larger ones at C cover the F counterbores in step 7), then nuts, snug. Indicate the datum long edge parallel to X, tap the plate to adjust, and tighten the three nuts a little at a time. No step clamps from here on."],
    ["*", "note", "6. Ends, to 11.181″ long, feeding in Y, each in one continuous pass per depth: nothing is in the way, and each end has a bolt within 3/4″ of the cut. Pick up the same marked spot on the left end again and re-zero X at the same offset as in step 3 (A is fine within ±0.020″ of 8.3465″ from the finished end; what lines up with A is drilled from the squared end). Square the left end, approaching the X setting from the same direction every pass; finish with 0.005″. Then square the right end by the X dial: with zero still at the left end, the cutter's center goes to 11.181″ plus half the cutter's measured diameter (11.3685″ for a full 3/8″), counting whole turns with a pencil tally. Rough it about 0.020″ long and check with a steel rule (about 11-3/16″) to catch a miscounted turn before the finishing pass. The datum (left) end matters most; the far end only sets the length."],
    ["*", "note", "7. Flip bottom face up (the datum moves to the new lower-left) and bolt it down through H, A and C on the same blocks and bars. Indicate the datum edge parallel to X and tighten. Pick up the datum end and edge. Spot, drill 17/64 and counterbore D and E; drill and tap G. Counterbore F over the holes drilled in step 4 with a piloted 7/16 counterbore (17/64 pilot), or center the spindle on each with a 17/64 drill shank in a collet and use a 7/16 end mill. The bolts hold it; no clamps needed."],
    ["*", "note", "8. Arc slots B on the rotary table: center A on the table, bolt down through D3 and D6 into two opposite T-slots, sweep the long edge square to the table's zero, then cut B1 (−43° to −27°) and B2 (+27° to +43°) at 2.756″ radius with an 11/32 end mill in light passes."],
  ]],
  ["Upright", 2, "3/4″ × 6″ 6061-T6511 flat bar, 5″ long each", [up_x[1] - up_x[0], up_t, up_h], [
    ["front", "outline", rect(up_x[1] - up_x[0], up_h)],
    ["front", "hole", -up_x[0], pivot_h, 12.7, "Ø1/2 ream thru (latitude pivot shoulder bolt)"],
    ["front", "arc", -up_x[0], pivot_h, ls[0], ls[1], ls[2], 10.3, "{10.3} wide slot thru (13/32 end mill), latitude lock 3/8 SHCS"],
    ["bottom", "outline", rect(up_x[1] - up_x[0], up_t)],
    for (x = up_screw_x) ["bottom", "hole", x - up_x[0], up_t/2, tap_14_20, T1420(15)],
    ["*", "note", "1. Saw two blanks (the size is in the title block on the drawing page). Square them on the table, not in the vise: each lies flat on parallels or riser blocks (inside the outline, so the cutter can pass the bottom edge). Setup drawings: drawings/setup-upright-edges.svg (step 3) and setup-upright-ends.svg (step 4), setup-upright-drill.svg (step 7). Leave the 3/4″ faces alone; the pivot clamps on this thickness."],
    ["*", "note", "2. A stop: 4″ of 1″ square bar, shorter than the upright so the end mill clears it at both ends in step 4, with two holes for T-slot bolts. Bolt it over the back T-slot (clamp arms there would be in the cutter's way). Indicate its front face parallel to X within 0.001″ (indicator in the spindle, run X along it)."],
    ["*", "note", "3. Long edges, one upright at a time: clamp it with the arms coming in from the ends and mill the front long edge straight, feeding in X. Turn it 180° so that milled edge sits against the stop, tap it against it with a soft mallet, clamp from the ends again, and mill the new front edge to 4.567″ (rough, then a light finishing pass). Do the second upright the same way without touching the Y dial between them, so both come out the same width. The stop makes the edges parallel. Brush chips off the stop and the edges at every reset."],
    ["*", "note", "4. Ends, one upright at a time, long edge against the stop (there's no room to clamp from the front): two clamps from the right end, side by side, pads on the right half; mill the left end square feeding in Y toward you (conventional on this end; light passes, the clamps hold it). Move both clamps to the left end, re-tap the part against the stop, and mill the right end to 4.724″ feeding away from you (conventional there, and the stop takes the push), cut a little long, measure with calipers, then take the last pass to size. The stop sets squareness, so moving the clamps doesn't hurt it."],
    ["*", "note", "5. Clamp the two uprights together, edges flush, and drill 31/64 then ream A through both at once, so the pivots line up."],
    ["*", "note", "6. Arc slot B on the rotary table, one upright at a time: center A on the table, then cut from −23° to +13° at 1.392″ radius with a 13/32 end mill."],
    ["*", "note", "7. C1–C3, both uprights at once, standing on the table (the vise is too tall): stand them face to face on their top edges, bottom edges up, ends and bottom edges flush, and clamp them together low at each end (C-clamps or parallel clamps). Push the pair against the stop bar (still bolted down and indicated to X) and clamp it there sideways; add a step clamp on each end of the top edge, clear of C1–C3, if your step blocks stack that high. Check the faces are vertical with a square on the table. Edge-find one end and the outer face: each upright's holes are on its centerline, {9.525} in from its outer face, so the second part's are {19.05} further in Y. Center drill, #7 drill, then tap 1/4-20 with the spindle as a guide (power off, turn the chuck by hand), backing off every turn: the tap twists the setup harder than the drill does."],
  ]],
  ["Clevis A (latitude screw, base end)", 1, "1-3/4″ × 3″ 6061-T6511 flat bar", [30, 2*clev_w2, ca_h], [
    ["side", "outline", [[0, 0], [2*clev_w2, 0], [2*clev_w2, ca_h], [clev_w2 + slot_a_w2, ca_h], [clev_w2 + slot_a_w2, A[1] - 18],
                         [clev_w2 - slot_a_w2, A[1] - 18], [clev_w2 - slot_a_w2, ca_h], [0, ca_h]]],
    ["side", "rect", clev_w2 - slot_a_w2, A[1] - 18, clev_w2 + slot_a_w2, ca_h,
     str("slot {", 2*slot_a_w2, "} wide × {", ca_h - (A[1] - 18), "} deep from the top, thru")],
    ["front", "outline", rect(30, ca_h)],
    ["front", "hole", 15, A[1], pin_d, "Ø1/4 ream thru both cheeks (shoulder bolt pins)"],
    ["bottom", "outline", rect(30, 2*clev_w2)],
    for (x = [-8, 8], y = [-21.7, 21.7]) ["bottom", "hole", 15 + x, clev_w2 - y, tap_14_20, T1420(15)],
    ["*", "note", "1. Square a block to 1.181 × 2.181 × 3.296."],
    ["*", "note", "2. Mill the slot from the top end with an end mill no wider than the slot, in several depth passes. As made: 1.520″ wide, both walls 0.330″ (1.236″ was intended); swivel block A is longer to suit."],
    ["*", "note", "3. Drill and ream B straight through both cheeks in one pass, so the pin holes line up."],
    ["*", "note", "4. Bottom up: drill and tap the four 1/4-20 holes (C1–C4)."],
  ]],
  ["Swivel block A", 1, "1″ square 6061-T6511 bar", [24, swivel_w, 24], [
    ["top", "outline", rect(24, swivel_w)],
    ["top", "hole", 12, swivel_w/2, 10, "Ø25/64 drill thru (latitude screw passes clear)"],
    ["front", "outline", rect(24, 24)],
    ["front", "hole", 12, 12, tap_10_24, "#25 drill thru; tap #10-24 × {12.7} deep from both {24} × {24} faces"],
    ["*", "note", "1. Square a block to 0.945 × 1.465 × 0.945. The length suits clevis A's 1.520″ slot: check it slides in with about 0.055″ of play."],
    ["*", "note", str("2. Drill B (#25) through the full {", swivel_w, "} while the block is solid, pecking, so both pins share one straight hole.")],
    ["*", "note", "3. Drill A (25/64) through the top, across B, centered on the length so the latitude screw lines up with clevis B."],
    ["*", "note", "4. Tap B {12.7} deep from each end."],
    ["*", "note", "5. Run the 25/64 drill through A again to clear the burrs, and check the latitude screw turns freely."],
    ["*", "note", "6. In the clevis the shoulder bolts' heads stand about 0.14″ off its outer faces: the shoulders seat on the block."],
  ]],
  ["Clevis B (latitude screw, RA end)", 1, "1-3/4″ × 3″ 6061-T6511 flat bar", [40, 2*clev_w2, 40], [
    ["top", "outline", [[0, 0], [40, 0], [40, clev_w2 - slot_w2], [10, clev_w2 - slot_w2], [10, clev_w2 + slot_w2],
                        [40, clev_w2 + slot_w2], [40, 2*clev_w2], [0, 2*clev_w2]]],
    ["top", "rect", 10, clev_w2 - slot_w2, 40, clev_w2 + slot_w2, str("slot {", 2*slot_w2, "} wide × {30} deep from the open end, thru")],
    ["front", "outline", rect(40, 40)],
    ["front", "hole", cb_pin, 20, pin_d, "Ø1/4 ream thru both cheeks (shoulder bolt pins)"],
    ["side", "outline", rect(2*clev_w2, 40)],
    for (p = ra_clevis_screws()) ["side", "hole", p[0] + clev_w2, p[1] - (ra_pz - 20), tap_10_24,
                                  str(T1024(18), " (from the RA end wall)")],
    ["*", "note", "1. Square a block to 1.575 × 2.181 × 1.575."],
    ["*", "note", "2. Mill the slot in from the open end, {30} deep, in several passes."],
    ["*", "note", "3. Drill and ream B straight through both cheeks in one pass."],
    ["*", "note", "4. Back face up: drill and tap C1–C4 into it. Check them against the RA end wall's holes before assembly."],
  ]],
  ["Nut block B", 1, "1″ square 6061-T6511 bar", [20, 30, 20], [
    ["top", "outline", rect(20, 30)],
    ["top", "hole", 10, 15, tap_38_16, "3/8-16 tap (5/16 drill) thru (latitude screw)"],
    ["front", "outline", rect(20, 20)],
    ["front", "hole", 10, 10, tap_10_24, "#25 drill thru; tap #10-24 from both {20} × {20} faces as far as the 3/8-16 hole"],
    ["*", "note", "1. Square a block to 0.787 × 1.181 × 0.787."],
    ["*", "note", "2. Drill B (#25) through the full {30} while the block is solid, pecking, so both pins share one straight hole."],
    ["*", "note", "3. Drill A 5/16 through the top, across B, and tap it 3/8-16, keeping the tap square (start it in the mill)."],
    ["*", "note", "4. Tap B #10-24 from each face, stopping at A; running on into the far side could cross-thread it."],
    ["*", "note", "5. Run the 3/8-16 tap through A again to clean up the threads."],
    ["*", "note", "6. Check: with both shoulder bolts seated, neither tip shows in A and the latitude screw turns freely. The bolt threads must be no longer than 0.385″."],
  ]],
  ["Azimuth block", 1, "1-3/4″ × 3″ 6061-T6511 flat bar", [20, 50, 30], [
    ["side", "outline", [[0, 0], [12, 0], [12, 24], [38, 24], [38, 0], [50, 0], [50, 30], [0, 30]]],
    ["side", "rect", 12, 0, 38, 24, "slot {26} wide × {24} tall from the bottom, thru (pin clearance)"],
    ["front", "outline", rect(20, 30)],
    ["front", "hole", 10, 16, tap_14_20, "1/4-20 tap (#7 drill) thru both posts (azimuth thumb screws)"],
    ["bottom", "outline", rect(20, 50)],
    for (y = [-19, 19]) ["bottom", "hole", 10, 25 - y, tap_14_20, T1420(10)],
    ["*", "note", "1. Square a block to 0.787 × 1.969 × 1.181."],
    ["*", "note", "2. Mill the slot up from the bottom."],
    ["*", "note", "3. Drill #7 straight through both posts in one pass and tap 1/4-20 through both, so the thumb screws line up."],
    ["*", "note", "4. Bottom up: drill and tap the two mounting holes in the posts."],
  ]],
  ["Tripod adapter (datum at center)", 1, "1″ × 8″ × 8″ 6061 plate, cut to size by the supplier", [adapter_af, adapter_af, adapter_t], [
    ["top", "outline", [for (i = [0:7]) let(a = 22.5 + 45*i, r = adapter_af/2/cos(22.5)) [r*cos(a), r*sin(a)]]],
    ["top", "hole", 0, 0, 12.7, "Ø1/2 ream × {8} deep (press in the 1/2 × 1 azimuth pivot dowel)"],
    ["top", "hole", az_pin_x - az_x, 0, az_pin_d, "Ø3/8 ream × {16} deep (press in the 3/8 × 2-1/4 dowel)"],
    for (s = [-1, 1]) ["top", "hole", hold_r*cos(s*hold_a), hold_r*sin(s*hold_a), tap_516_18,
                       "5/16-18 tap (F drill) × {15} deep (azimuth locks)"],
    for (i = [0:2]) let(a = tripod_a0 + 120*i)
        ["top", "hole", tripod_pcd/2*cos(a), tripod_pcd/2*sin(a), clr_516,
         "Ø21/64 drill thru, cbore Ø17/32 × {8.5} deep for 5/16 SHCS (tripod head)"],
    ["bottom", "outline", [for (i = [0:7]) let(a = 22.5 + 45*i, r = adapter_af/2/cos(22.5)) [r*cos(a), r*sin(a)]]],
    ["bottom", "hole", 0, 0, tap_12_13, "1/2-13 tap (27/64 drill) × {15} deep (Meade tension rod)"],
    ["*", "blank", "No saw cut: use the 8″ × 8″ piece as it came   ·   no squaring: the outline is cosmetic and the datum is the center"],
    ["*", "note", "1. No squaring: the outline is cosmetic, and every hole is located from the center. The piece's four cut edges are four of the flats as they come (within 1/32″ of 8″ is fine). File the saw marks and break the edges. Measure the width and length with calipers and write them down."],
    ["*", "note", "2. Clamp it to the mill table on two riser bars (equal height, see the first page) running across the plate, centered 1.25″ left of center and 3.0″ right of center (on the D2 side and the B/C side). Only the three D holes go through, and both lanes miss them; A, B, C and E are blind. Two step clamps on each bar, pads directly over the bars. Indicate one edge parallel to X."],
    ["*", "note", "3. Find the center: the plate is wider than the Y travel, so the edge finder can't touch both edges in Y. Pick up the near edge and move half the measured width in Y; pick up one end and move half the measured length in X. Zero both dials there, the datum. Spot it, and scribe the center lines on both faces for later."],
    ["*", "note", "4. Drill 31/64 and ream A {8} deep; drill 23/64 and ream B {16} deep."],
    ["*", "note", "5. Drill and tap C, and drill and counterbore D, from the X/Y positions in the table: they're all within 2.8″ of center, so one setup reaches them without moving the part."],
    ["*", "note", "6. Octagon corners (cosmetic; ±0.020″ is fine): scribe the four 45° flats, 4.000″ from center (from the center lines: a line through the points 5.657″ out along each center line), and saw the corners off just outside the lines. File to the lines."],
    ["*", "note", "7. Bottom up: find the center again the same way (near edge plus half the width, one end plus half the length); check it against the scribed lines. Drill 27/64 {15} deep and tap 1/2-13; there is only about 0.09″ of metal between this hole and A, so stop at depth."],
  ]],
];

if (part == "drawing") echo(drawing = drawing());

// ---------------------------------------------------------------- assembly

// Latitude pivot and lock bolts (bought parts, for the views): a 1/2" x 3/4"
// shoulder bolt through each upright into the RA cheek, and a 3/8-16 SHCS
// through each arc slot.  `out` pushes them outward for the exploded view.
module along_y_between(y0, y1, d) translate([0, min(y0, y1), 0]) rotate([-90, 0, 0]) cylinder(d = d, h = abs(y1 - y0));

module latitude_bolts(l = lat, out = 0) {
    lp = tilt(lock, l);
    color("dimgray") for (s = [-1, 1]) {
        yo = s*(up_y0 + up_t) + s*out;              // upright outer face
        yi = s*up_y0 + s*out;                       // upright inner face
        translate([0, 0, pivot_h]) {
            along_y_between(yo, yo + s*7.9, 19.05);           // head
            along_y_between(yi, yo, 12.7);                    // shoulder
            along_y_between(yi - s*15.9, yi, 9.5);            // 3/8-16 thread into the cheek
        }
        translate([lp[0], 0, pivot_h + lp[1]]) {
            along_y_between(yo + s*1.6, yo + s*11.1, 14.3);   // SHCS head
            along_y_between(yo, yo + s*1.6, 20.6);            // washer
            along_y_between(yi - s*12, yo, 9.5);              // shank
        }
    }
}

// x > 0 pulls the parts apart: adapter and base down, uprights out, the
// latitude screw and its blocks south, the RA housing up.
module assembly(l = lat, x = 0) {
    color("lightsteelblue") translate([0, 0, -x]) base_plate();
    color("silver") { translate([0, x, 0]) upright(1); translate([0, -x, 0]) upright(-1); }
    color("tan") translate([0, 0, x/3]) az_block();
    translate([0, 0, -2*x]) { color("dimgray") adapter(); az_pin(); pivot_pin(); }
    translate([-x, 0, 0]) { color("tan") { clevis_a(); swivel_a(l); } rod(l); }
    latitude_bolts(l, 2*x);
    translate([0, 0, 1.5*x]) place_ra(l) {
        ra_housing();
        color("tan") { clevis_b(); nut_b(l); }
    }
}

// For ../mount.scad, which pulls this file in with `use` (module names
// there must not clash with the other files' `assembly`).
module base_assembly(l = lat) assembly(l);
module base_place_ra(l = lat) place_ra(l) children();

// See-through: the base, uprights, adapter, blocks and clevises ghosted; the
// pins, latitude screw and bolts solid, and the RA housing in its own x-ray.
module xray(l = lat) {
    %base_plate(); %upright(1); %upright(-1); %adapter(); %az_block();
    %clevis_a(); %swivel_a(l);
    az_pin(); pivot_pin(); rod(l);
    latitude_bolts(l);
    place_ra(l) {
        ra_housing_xray();
        %clevis_b(); %nut_b(l);
    }
}

echo(str("strut length: ", strut_len(lat_min), " mm at ", lat_min, "°, ",
         strut_len(lat_max), " mm at ", lat_max, "° (",
         (strut_len(lat_min) - strut_len(lat_max))/(lat_max - lat_min), " mm/°)"));

if (part == "assembly")   assembly();
if (part == "exploded")   assembly(lat, 45);
if (part == "xray")       xray();
if (part == "base_plate") base_plate();
if (part == "upright")    upright(1);
if (part == "clevis_a")   clevis_a();
if (part == "swivel_a")   swivel_a(lat_mid);
if (part == "clevis_b")   clevis_b();
if (part == "nut_b")      nut_b(lat_mid);
if (part == "az_block")   az_block();
if (part == "adapter")    adapter();
