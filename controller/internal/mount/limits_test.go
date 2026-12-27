package mount

import (
	"encoding/binary"
	"math"
	"testing"
	"time"

	"github.com/warthog618/go-gpiocdev"
	"go.bug.st/serial"
)

const deg = math.Pi / 180

func TestAltitude(t *testing.T) {
	m := Mount{latitude: 40}
	for h := -175.0; h < 180; h += 10 {
		for d := -60.0; d <= 80; d += 10 {
			want := math.Asin(math.Sin(40*deg)*math.Sin(d*deg) + math.Cos(40*deg)*math.Cos(d*deg)*math.Cos(h*deg))
			if got := m.altitude(axes(h*deg, d*deg)); math.Abs(got-want) > 1e-9 {
				t.Fatalf("ha %f dec %f: got %f, want %f", h, d, got/deg, want/deg)
			}
		}
	}
}

// Whatever the direct path does, the way around by the pole stays up.
func TestWayAroundIsClear(t *testing.T) {
	for _, lat := range []float64{25, 40, 55} {
		m := Mount{latitude: lat}
		type angles struct{ ra, dec float64 }
		var points []angles
		for h := -175.0; h < 180; h += 15 {
			for d := -60.0; d <= 80; d += 10 {
				if ra, dec := axes(h*deg, d*deg); m.inTravel(ra, dec) == nil {
					points = append(points, angles{ra, dec})
				}
			}
		}

		var dips int
		for _, a := range points {
			for _, b := range points {
				if !m.clear(a.ra, a.dec, b.ra, b.dec) {
					dips++
				}
				if !m.clear(a.ra, a.dec, a.ra, 0) || !m.clear(a.ra, 0, b.ra, 0) || !m.clear(b.ra, 0, b.ra, b.dec) {
					t.Fatalf("lat %f: no way from %v to %v", lat, a, b)
				}
			}
		}
		if dips == 0 {
			t.Errorf("lat %f: expected some direct paths to dip", lat)
		}
	}
}

func TestGotoRefusals(t *testing.T) {
	m, port, _, _ := testMount(Idle)
	m.latitude = 40
	for _, tc := range []struct{ ha, dec float64 }{{0, -60}, {120, 0}, {0, 100}} {
		if err := m.Goto(m.WithHA(tc.ha, time.Now()), tc.dec*deg); err == nil {
			t.Errorf("went to ha %f dec %f", tc.ha, tc.dec)
		}
	}
	if port.writes != 0 || m.busy() {
		t.Error("a refused goto did something")
	}
}

func TestTrackingStopsAtLimits(t *testing.T) {
	for _, tc := range []struct {
		name    string
		ra, dec float64 // degrees
		state   state
	}{
		{"inside", 94, -50, Tracking},
		{"past the RA limit", 96, -50, Idle},
		{"below the horizon", 10, 90, Idle},
	} {
		m, _, ra, _ := testMount(Tracking)
		m.latitude = 40
		m.ra.angle, m.dec.angle = tc.ra*deg, tc.dec*deg
		if err := m.enforce(); err != nil {
			t.Fatal(err)
		}
		if m.ra.state != tc.state {
			t.Errorf("%s: state %d, want %d", tc.name, m.ra.state, tc.state)
		}
		if tc.state == Idle && ra.velocity(t) != 0 {
			t.Errorf("%s: still turning", tc.name)
		}
		if math.Abs(m.ra.position(time.Now())-tc.ra*deg) > 1e-4 {
			t.Errorf("%s: lost its position", tc.name)
		}
	}
}

// fakePico does the firmware's part: for each message, it toggles each axis
// that has steps to count.
type fakePico struct {
	serial.Port
	m    *Mount
	legs chan [2]uint16
}

func (f *fakePico) Write(p []byte) (int, error) {
	ra, dec := binary.LittleEndian.Uint16(p[2:]), binary.LittleEndian.Uint16(p[4:])
	f.legs <- [2]uint16{ra, dec}
	toggle := func(steps uint16, listen func(gpiocdev.LineEvent)) {
		n := 3
		if steps == 0 {
			n = 0
		} else if steps <= 100 {
			n = 2
		}
		for range n {
			listen(gpiocdev.LineEvent{})
		}
	}
	go toggle(ra, f.m.ra.listen)
	go toggle(dec, f.m.dec.listen)
	return len(p), nil
}

// A meridian flip on a southern object has to go by way of the pole.
func TestFlipGoesByThePole(t *testing.T) {
	t.Parallel()
	m, _, _, _ := testMount(Tracking)
	pico := &fakePico{m: m, legs: make(chan [2]uint16, 10)}
	m.port = pico
	m.latitude = 40
	m.ra.angle, m.dec.angle = 94*deg, -120*deg // dec -30, just past the meridian

	if err := m.Goto(m.WithHA(4, time.Now()), -30*deg); err != nil {
		t.Fatal(err)
	}
	if err := m.Goto(m.WithHA(4, time.Now()), -30*deg); err == nil {
		t.Error("a second goto got in")
	}

	var busy bool
	for range 200 {
		time.Sleep(50 * time.Millisecond)
		m.locked(func() error { busy = m.busy(); return nil })
		if !busy {
			break
		}
	}
	if busy {
		t.Fatal("never got there")
	}

	close(pico.legs)
	var got [][2]uint16
	for l := range pico.legs {
		got = append(got, l)
	}
	if len(got) != 3 || got[0][0] != 0 || got[0][1] < 9000 || got[1][0] < 4000 || got[1][1] != 0 || got[2][0] > 2 || got[2][1] < 9000 {
		t.Errorf("legs (ra, dec steps): %v", got)
	}
	if m.ra.state != Tracking || math.Abs(m.ra.position(time.Now())+86*deg) > 0.1*deg || math.Abs(m.dec.angle-120*deg) > 1e-9 {
		t.Errorf("ended up at ra %f dec %f, state %d", m.ra.angle/deg, m.dec.angle/deg, m.ra.state)
	}
}

func TestStopCancelsRoute(t *testing.T) {
	t.Parallel()
	m, port, _, _ := testMount(Tracking) // this firmware never answers
	m.latitude = 40
	m.ra.angle, m.dec.angle = 94*deg, -120*deg
	if err := m.Goto(m.WithHA(4, time.Now()), -30*deg); err != nil {
		t.Fatal(err)
	}
	if err := m.Stop(); err != nil {
		t.Fatal(err)
	}
	time.Sleep(time.Second)
	m.locked(func() error {
		if port.writes != 1 || m.route != nil || m.ra.state != Idle || m.dec.state != Idle {
			t.Errorf("carried on after Stop: %d messages, ra %d, dec %d", port.writes, m.ra.state, m.dec.state)
		}
		return nil
	})
}

func TestStoppedSlewNeedsHomeOrSync(t *testing.T) {
	for name, recover := range map[string]func(*Mount) error{
		"home": (*Mount).Home,
		"sync": func(m *Mount) error { return m.Sync(m.WithHA(-30, time.Now()), 20*deg) },
	} {
		m, port, _, _ := testMount(Idle)
		m.latitude = 40
		there := m.WithHA(30, time.Now())
		if err := m.Goto(there, 20*deg); err != nil {
			t.Fatal(err)
		}
		if err := m.Stop(); err != nil {
			t.Fatal(err)
		}
		m.settled = time.Time{} // as if settleTime had passed

		if err := m.Goto(there, 20*deg); err == nil || port.writes != 1 {
			t.Fatalf("%s: went ahead without knowing where it is", name)
		}
		if err := recover(m); err != nil {
			t.Fatal(err)
		}
		if name == "sync" {
			// not the side nearest to where the goto was headed (-60°)
			if ra, dec := axes(-30*deg, 20*deg); math.Abs(m.ra.angle-ra) > 1e-9 || math.Abs(m.dec.angle-dec) > 1e-9 {
				t.Errorf("synced to ra %f dec %f", m.ra.angle/deg, m.dec.angle/deg)
			}
		}
		if err := m.Goto(there, 20*deg); err != nil {
			t.Errorf("%s: still refused: %s", name, err)
		}
	}
}

// Stopping anything but a slew leaves the position good.
func TestStopWhileTrackingIsntLost(t *testing.T) {
	m, _, _, _ := testMount(Tracking)
	m.latitude = 40
	if err := m.Stop(); err != nil {
		t.Fatal(err)
	}
	if err := m.Goto(m.WithHA(30, time.Now()), 20*deg); err != nil {
		t.Error(err)
	}
}
