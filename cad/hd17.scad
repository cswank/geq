// Shared definitions for the Harmonic Drive CSF-17-100-2UH axes.
//
// Gear dimensions come from the Harmonic Drive catalog (CSF/CSG, tables
// 28, 29, 33) and drawing csf-17-xx-2uh.pdf, corrected from the real unit
// (flange marked 17-100-113507-12) where marked MEASURED.  Everything marked
// VERIFY should be measured before cutting metal.
//
// The gear is modeled along +Z: the case flange seats at z = 0, the output
// is toward +Z and the input (wave generator) toward -Z.

$fn = 96;
e = 0.01;

// ---------------------------------------------------------------- gear
hd_flange_d   = 79;    // øA
hd_flange_t   = 8;     // D (CSF), read 7.92                     MEASURED
hd_pcd        = 71;    // øb, case bolt circle
hd_body_d     = 63;    // øO h7, case fit surface (read 62.92)            MEASURED
hd_body_len   = 24.1;  // flange seat -> outer ring face           VERIFY
hd_out_proud  = 1.4;   // outer ring face -> output face           VERIFY
hd_hub_h      = 6.35;  // flange's input face -> hub end            MEASURED
hd_hub_d      = 19;    // wave generator hub, from photos
hd_input_len  = hd_flange_t + hd_hub_h;  // flange seat -> hub end
hd_spigot_d   = 48;    // øT h7, input pilot (read 47.93)          MEASURED
hd_spigot_h   = 1.65;  // it stands only this far past the flange   MEASURED
hd_set_h      = 3.5;   // access hole height for the hub set screws; they read about
                       // 3.0 to 3.4, and the 5 mm hole has 1.5 to spare MEASURED
hd_out_face_d = 38;    // output flange mating face
hd_out_pcd    = 27;    // øX, 6x M5x10 in output flange
hd_out_pilot  = 10;    // øR1 H7, output center bore
hd_wg_bore    = 8;     // øU H7, wave generator bore; a shaft goes in 24.8  MEASURED

hd_out_z = hd_body_len + hd_out_proud;   // output face

// Flange holes, from photos of the real unit: four groups 90 apart, each a
// tapped M4 with a through hole 15 either side of it.  At these angles the
// groups sit on the diagonals, clear of the set screw access hole.
flange_tapped = [45, 135, 225, 315];
flange_thru   = [30, 60, 120, 150, 210, 240, 300, 330];

gear_t   = 22;   // plate the gear seats in; must be < hd_body_len
ra_gear_t = 25.4;  // the RA one as made: the 1" plate left at full thickness
spacer_t = 5;    // under anything bolted to the output; clears the
                 // outer-ring screw heads                          VERIFY

// Disk that pilots on the ø48 spigot and bolts to the flange's M4 holes.
pilot_disk_d = 81;   // 1 mm wall outside the head counterbores
pilot_recess = 7.5;   // clears the hub by about 1 mm
access_d     = 5;     // hex key hole to the hub's set screws, at -Y

// ---------------------------------------------------------------- threads
// Threads we tap ourselves are imperial.  The gear's own tapped holes (M4
// flange, M5 output) and the motors (M3) stay metric.
tap_8_32   = 3.45;  // #29 drill
tap_10_24  = 3.80;  // #25 drill
tap_14_20  = 5.11;  // #7 drill
tap_38_16  = 7.94;  // 5/16" drill
clr_8      = 4.5;   // #8 SHCS: 0.177" clearance, 5/16" x 0.18" counterbore
clr_10     = 5.5;   // #10 SHCS: 0.217" clearance, 3/8" x 0.21" counterbore
clr_14     = 6.7;   // 1/4" SHCS: 0.266" clearance, 7/16" x 0.26" counterbore

// ---------------------------------------------------------------- motor
nema_sq = 42.3; nema_holes = 31; nema_boss = 22; nema_shaft = 24;

// ---------------------------------------------------------------- helpers
module ring_of(n, pcd, a0 = 0) {
    for (i = [0:n-1]) rotate([0, 0, a0 + i*360/n]) translate([pcd/2, 0, 0]) children();
}

module at_angles(as, pcd) {
    for (a = as) rotate([0, 0, a]) translate([pcd/2, 0, 0]) children();
}

module hole(d, l) { translate([0, 0, -e]) cylinder(d = d, h = l + 2*e); }

module cbore_hole(d, cd, cdepth, l) {
    hole(d, l);
    translate([0, 0, l - cdepth]) cylinder(d = cd, h = cdepth + e);
}

// ---------------------------------------------------------------- parts

// Goes between the output flange and whatever bolts to it.
module spacer() {
    difference() {
        cylinder(d = hd_out_face_d, h = spacer_t);
        hole(hd_out_pilot + 0.2, spacer_t);
        ring_of(6, hd_out_pcd) hole(5.5, spacer_t);
    }
}

// The top of a pilot disk: the ø48 spigot pocket, pockets for the heads of
// the screws that hold the gear in its plate, and M4 counterbored holes
// into the flange, and a radial hole to the hub's set screws.  Subtract from
// a disk of thickness t whose top is z = 0.  head_d is the pocket and
// counterbore diameter.
module pilot_disk_cuts(t, head_d = 7.5) {
    translate([0, 0, -pilot_recess]) hole(hd_spigot_d, pilot_recess);          // ø48 H7
    translate([0, 0, -4.5]) at_angles(flange_thru, hd_pcd) hole(head_d, 4.5);  // #8 heads
    at_angles(flange_tapped, hd_pcd) mirror([0, 0, 1])
        cbore_hole(4.5, head_d, 4.5, t);                                         // M4 into the flange
    translate([0, 0, -hd_set_h]) rotate([90, 0, 0]) hole(access_d, pilot_disk_d/2);
}

// ---------------------------------------------------------------- reference parts

module hd17() {
    color("dimgray") {
        translate([0, 0, -hd_flange_t]) difference() {
            cylinder(d = hd_flange_d, h = hd_flange_t);
            at_angles(flange_thru, hd_pcd) hole(4.5, hd_flange_t);
            at_angles(flange_tapped, hd_pcd) hole(3.3, hd_flange_t);
        }
        cylinder(d = hd_body_d, h = hd_body_len);
        cylinder(d = hd_out_face_d, h = hd_out_z);
        translate([0, 0, -hd_flange_t - hd_spigot_h]) cylinder(d = hd_spigot_d, h = hd_spigot_h);
        translate([0, 0, -hd_input_len]) difference() {
            cylinder(d = hd_hub_d, h = hd_hub_h);
            hole(hd_wg_bore, hd_hub_h);
        }
    }
}

// Mounting face at z = 0, body toward -Z, shaft toward +Z.
module nema17(len = 48) {
    color("black") {
        translate([-nema_sq/2, -nema_sq/2, -len]) cube([nema_sq, nema_sq, len]);
        cylinder(d = nema_boss, h = 2);
        cylinder(d = 5, h = nema_shaft);
    }
}
