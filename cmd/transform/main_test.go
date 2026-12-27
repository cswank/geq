package main

import (
	"math"
	"testing"
)

func TestCoords(t *testing.T) {
	for _, tc := range []struct {
		ra, dec       string
		raDeg, decDeg float64
	}{
		{"00:42:44.35", "+41:16:08.6", 10.684792, 41.269056},
		{"05:35:16.48", "-05:23:22.8", 83.818667, -5.389667},
		{"00:12:06.09", "-00:24:54.8", 3.025375, -0.415222},
	} {
		ra, dec, err := coords(tc.ra, tc.dec)
		if err != nil {
			t.Fatal(err)
		}
		if math.Abs(ra*180/math.Pi-tc.raDeg) > 1e-5 || math.Abs(dec*180/math.Pi-tc.decDeg) > 1e-5 {
			t.Errorf("%s %s: got %f, %f degrees", tc.ra, tc.dec, ra*180/math.Pi, dec*180/math.Pi)
		}
	}
}
