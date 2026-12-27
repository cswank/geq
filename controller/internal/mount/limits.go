package mount

import (
	"fmt"
	"log"
	"math"
	"time"
)

const (
	// pathSlack is how far below the horizon, in degrees, a slew may pass
	pathSlack = 1.0

	// legPause is how long the firmware gets to go back to listening between
	// the slews of a route
	legPause = 500 * time.Millisecond
)

// route is the rest of a goto that has started back toward the pole: turn RA
// to ra, then Dec to dec.  The angles are right for start.
type route struct {
	ra, dec float64
	start   time.Time
}

// altitude is how high the scope points, in radians, for a pair of axis
// angles.
func (m *Mount) altitude(raAngle, decAngle float64) float64 {
	lat := degreesToRadians(m.latitude)
	up := math.Cos(decAngle)*math.Sin(lat) - math.Sin(decAngle)*math.Sin(raAngle)*math.Cos(lat)
	return math.Asin(max(-1, min(1, up)))
}

// inTravel says why the mount shouldn't stay at a pair of axis angles.
func (m *Mount) inTravel(raAngle, decAngle float64) error {
	if math.Abs(raAngle) > degreesToRadians(raLimit) {
		return fmt.Errorf("the RA axis is at its travel limit")
	}
	if m.altitude(raAngle, decAngle) < degreesToRadians(horizon) {
		return fmt.Errorf("that's below the horizon")
	}
	return nil
}

// clear is true if slewing straight from one pair of axis angles to another
// keeps the scope above the horizon.  Both motors run at the same speed, so
// the axis with fewer motor revolutions to go gets there first.
func (m *Mount) clear(ra0, dec0, ra1, dec1 float64) bool {
	raRevs := (ra1 - ra0) / (2 * math.Pi) * raGearRatio
	decRevs := (dec1 - dec0) / (2 * math.Pi) * decGearRatio
	part := func(revs, total float64) float64 {
		if revs >= math.Abs(total) {
			return 1
		}
		return revs / math.Abs(total)
	}

	// it may start a little low, if it tracked something down to the horizon
	lowest := min(degreesToRadians(horizon), m.altitude(ra0, dec0)) - degreesToRadians(pathSlack)
	for revs := 0.0; revs < max(math.Abs(raRevs), math.Abs(decRevs)); revs += 0.5 {
		if m.altitude(ra0+part(revs, raRevs)*(ra1-ra0), dec0+part(revs, decRevs)*(dec1-dec0)) < lowest {
			return false
		}
	}
	return true
}

// follow finishes a route once the slew back to the pole is done, unless a
// Stop cancels it.  Turning one axis at a time keeps the scope up: at the
// pole RA doesn't move where it points, and Dec alone takes the short way
// between two points that are above the horizon.
func (m *Mount) follow(r *route) {
	legs := []float64{0, r.dec}
	for i, dec := range legs {
		if !m.arrive(r) {
			return
		}

		err := m.locked(func() error {
			if m.route != r {
				return nil
			}
			if i == len(legs)-1 {
				m.route = nil
			}
			now := time.Now()
			return m.slew(r.ra+sidereal(now.Sub(r.start)), dec, now)
		})
		if err != nil {
			log.Printf("gave up on goto: %s", err)
			m.locked(func() error {
				if m.route == r {
					m.route = nil
				}
				return nil
			})
			return
		}
	}
}

// arrive waits for both axes to finish slewing and for the firmware to be
// ready for more.  It returns false if the route was cancelled.
func (m *Mount) arrive(r *route) bool {
	for {
		var cancelled, slewing bool
		m.locked(func() error {
			cancelled = m.route != r
			slewing = m.ra.state.slewing() || m.dec.state.slewing()
			return nil
		})
		switch {
		case cancelled:
			return false
		case !slewing:
			time.Sleep(legPause)
			return true
		}
		time.Sleep(50 * time.Millisecond)
	}
}

// watch stops tracking when it runs into a travel limit.
func (m *Mount) watch() {
	for range time.Tick(time.Second) {
		if err := m.locked(m.enforce); err != nil {
			log.Printf("error stopping at the travel limit: %s", err)
		}
	}
}

// enforce stops the RA motor if it's tracking past a travel limit; the caller
// holds the lock.
func (m *Mount) enforce() error {
	if m.ra.state != Tracking || m.busy() {
		return nil
	}

	now := m.ra.position(time.Now())
	reason := m.inTravel(now, m.dec.angle)
	if reason == nil {
		return nil
	}

	if err := m.ra.motor.Move(0); err != nil {
		return err // still tracking, so the next check tries again
	}
	log.Printf("stopped tracking: %s", reason)
	m.ra.angle = now
	m.ra.state = Idle
	if m.nudge != nil && m.nudge.axis == "ra" {
		m.nudge = nil
	}
	return nil
}
