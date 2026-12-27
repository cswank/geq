// The whole mount: tripod adapter, base and latitude wedge, RA housing,
// Dec housing, saddle and counterweight shaft, in the base's frame
// (X north, Z up, origin on the top of the base plate below the latitude
// pivot).  Each part comes from its own model:
//   base/base.scad        base, wedge, azimuth, tripod adapter, RA placement
//   ra/ra_housing.scad    RA housing (drawn by the base assembly)
//   dec/dec_housing.scad  Dec housing, saddle, counterweight shaft
//
// Swing it around:
//   openscad -D lat=40 -D ha=60 -D dec=-30 -o mount.png mount.scad
// lat: latitude (25-55).  ha: RA rotation, 0 = counterweight shaft straight
// down.  dec: saddle rotation about the Dec axis.

lat = 40;
ha  = 0;
dec = 0;

include <hd17.scad>
use <base/base.scad>
use <dec/dec_housing.scad>

module mount(lat = lat, ha = ha, dec = dec) {
    base_assembly(lat);
    base_place_ra(lat)
        translate([0, 0, hd_out_z + spacer_t]) rotate([0, 0, ha + 180])   // RA +X points down-south: turn it so ha = 0 hangs the counterweight
            translate([-dec_ra_x(), 0, 0]) dec_housing(dec);
}

mount();

// Counterweight shaft clearance (checked by hand, December 2026): its far
// end is lowest at ha = 0, where it hangs down and to the north, past the
// base plate's north end and the tripod adapter.  At lat 40 it ends about
// 0.4" below the base plate's top and 1.3" above the tripod head, 8.5" north
// of the tripod center (the head reaches 4"); at lat 25 it ends 7.2" out and
// 1.2" below the head's top, still outside it.  Elsewhere in its sweep it
// stays well above the base and uprights.
