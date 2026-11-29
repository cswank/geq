// Electronics enclosure: a tray hanging under the south overhang of the
// base plate (../base), holding the controller board (../../pcb) with the
// Pi under it.
//
// Frame: the base model's (X north, Z up, origin on the base plate top
// below the latitude pivot).
//
// Everything hangs from the board's four M3 holes: #4-40 standoffs from
// tapped holes in the base plate's underside down to the board, then longer
// ones from the board to the tray floor.  The tray is a cover held by the
// same four screws; the Pi hangs from the board on its own standoffs.
//
// Board coordinates (pcb/design.py): x along its 135 mm side, y along the
// 100 mm side, origin at its top-left.  Here board y = 0 (motor connectors)
// faces north and the Pi end (x = 135) faces east (+Y).
//
// Print in PETG/ASA, or bend from 1.5 mm aluminum with the same cutouts.
//
// Render:  openscad -D 'part="tray"' -o tray.stl enclosure.scad
// Parts: assembly, tray

part = "assembly";

$fn = 48;
e = 0.01;

// ---------------------------------------------------------------- from elsewhere
base_t     = 19.05;          // base plate
base_x     = [-172, 112];
base_w2    = 74.3;
adapter_x0 = -60;            // tripod adapter's south flat
board_w = 135; board_h = 100; board_t = 1.6;
board_holes = [[4, 4], [131, 4], [4, 96], [64, 96]];
pi_corner = [70, 42];        // under the board
pi5 = [85, 56];              // Pi 5 board (Zero 2 W: 65 x 30)

// ---------------------------------------------------------------- layout
wall    = 3;
gap     = 2;                 // board edge to wall
top_cl  = 16;                // board top to base plate: Pico on headers, caps, XH jacks
pi_gap  = 16;                // board to Pi: 16 mm standoffs clear a Pi 5 Active Cooler
under   = 6;                 // below the Pi: its bottom parts + air
stand_h = pi_gap + 1.5 + under;   // standoff from tray floor to board underside

board_x0 = adapter_x0 - wall - gap - 2;      // board's north edge (mount X)
board_yc = -4;                               // board centre (mount Y): all four holes land on the base plate

depth = top_cl + board_t + stand_h + wall;   // base plate underside to tray bottom
z_top = -base_t;                             // tray rim
z_board = z_top - top_cl - board_t;          // board underside

// board (bx, by) -> mount (X, Y)
function at(b) = [board_x0 - b[1], board_yc + b[0] - board_w/2];

in_x = [board_x0 - board_h - gap, board_x0 + gap];             // inside, mount X
in_y = [board_yc - board_w/2 - gap, board_yc + board_w/2 + 22]; // +22: Pi 5 overhang
out_x = [in_x[0] - wall, in_x[1] + wall];
out_y = [in_y[0] - wall, in_y[1] + wall];

// Where the hanger standoffs meet the base plate; ../base taps these #4-40 from below.
function hanger_holes() = [for (h = board_holes) at(h)];

// ---------------------------------------------------------------- tray

module cutout_x(by_, bz, w, h) {         // in the north wall; by_ = board x along it
    translate([in_x[1] - e, at([by_, 0])[1] - w/2, z_board + board_t + bz]) cube([wall + 2*e, w, h]);
}

module tray() {
    difference() {
        translate([out_x[0], out_y[0], z_top - depth]) cube([out_x[1] - out_x[0], out_y[1] - out_y[0], depth - 1]);
        translate([in_x[0], in_y[0], z_top - depth + wall]) cube([in_x[1] - in_x[0], in_y[1] - in_y[0], depth]);
        // #4-40 screws up into the board's standoffs
        for (h = board_holes) translate([at(h)[0], at(h)[1], z_top - depth - e]) {
            cylinder(d = 3.4, h = wall + 2*e);
            cylinder(d = 6, h = 1.5);
        }
        // north wall: the two motor jacks (board x 16, 46), cables come up to the RA housing
        for (x = [16, 46]) cutout_x(x, -1, 14, 11);
        // west wall: barrel jack and screw terminal (board y ~79 and ~60)
        translate([at([0, 79])[0] - 6, out_y[0] - e, z_board + board_t - 1]) cube([12, wall + 2*e, 12]);
        translate([at([0, 60])[0] - 6, out_y[0] - e, z_board + board_t - 1]) cube([12, wall + 2*e, 11]);
        // east wall: Pi 5 USB/Ethernet end (and the Zero's ports face the floor gap)
        translate([at([0, pi_corner[1]])[0] - pi5[1] + 2, in_y[1] - e, z_board - pi_gap - 1.5 - 3])
            cube([pi5[1] - 4, wall + 2*e, 21]);
        // east wall: Pico USB (board y ~20, x ~128)
        translate([at([0, 20])[0] - 6, in_y[1] - e, z_board + board_t + 1]) cube([12, wall + 2*e, 8]);
        // vents in the floor under the Pi
        for (i = [0:5]) translate([at([0, pi_corner[1] + 8 + i*7])[0] - 2, at([pi_corner[0] + 10, 0])[1], z_top - depth - e])
            cube([4, 45, wall + 2*e]);
    }
}

module standoffs() {   // #4-40 female hex standoffs, 1/4" across flats
    color("gold") for (h = board_holes) translate([at(h)[0], at(h)[1], 0]) {
        translate([0, 0, z_board + board_t]) cylinder(d = 7.3, h = top_cl, $fn = 6);
        translate([0, 0, z_top - depth + wall]) cylinder(d = 7.3, h = stand_h, $fn = 6);
    }
}

// ---------------------------------------------------------------- reference

module board() {
    color("darkgreen") translate([at([0, board_h])[0], at([0, 0])[1], z_board]) cube([board_h, board_w, board_t]);
    // Pi 5 under the board, ports off the east end
    color("seagreen") translate([at([0, pi_corner[1] + pi5[1]])[0], at([pi_corner[0], 0])[1], z_board - pi_gap - 1.5])
        cube([pi5[1], pi5[0], 1.5]);
    color("silver") translate([at([0, pi_corner[1] + pi5[1] - 2])[0], at([pi_corner[0] + 65, 0])[1], z_board - pi_gap])
        cube([pi5[1] - 4, 21, 15]);     // USB/Ethernet stack
}

module base_plate() {
    color("lightsteelblue", 0.4) translate([base_x[0], -base_w2, -base_t]) cube([base_x[1] - base_x[0], 2*base_w2, base_t]);
}

echo(str("tray: ", out_x[1] - out_x[0], " x ", out_y[1] - out_y[0], " x ", depth, " mm; hangers at ", hanger_holes(),
         "; standoffs ", top_cl, " and ", stand_h, " mm"));

if (part == "assembly") { tray(); board(); standoffs(); base_plate(); }
if (part == "tray") tray();
