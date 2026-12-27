package mount

import (
	"errors"
	"math"
	"sync"
	"testing"
	"time"

	"github.com/cswank/tmc2209"
	"github.com/warthog618/go-gpiocdev"
	"go.bug.st/serial"
)

// The local date is a day behind UTC's on evenings west of Greenwich.
func TestSiderealTimeIgnoresTimeZone(t *testing.T) {
	mst := time.FixedZone("MST", -7*3600)
	for _, h := range []int{12, 16, 18, 21, 23} {
		ts := time.Date(2026, 12, 26, h, 0, 0, 0, mst)

		// USNO's approximate GMST
		d := julianDate(ts) - 2451545.0
		want := math.Mod(18.697374558+24.06570982441908*d, 24)

		if got := greenwichSiderealTime(ts); math.Abs(wrapHours(got-want))*3600 > 1 {
			t.Errorf("%s: got %f, want %f", ts, got, want)
		}
	}
}

func TestHourAngleWraps(t *testing.T) {
	ts := time.Date(2026, 12, 27, 4, 0, 0, 0, time.UTC)
	m := Mount{ra: RA{longitude: -105}}
	lst := m.LocalSiderealTime(ts)

	for _, tc := range []struct {
		ha   float64 // hours
		want string
	}{
		{-2.51, "-02:30"},
		{-0.51, "-00:30"},
		{2.51, "02:30"},
		{11.51, "11:30"},
	} {
		ra := hoursToRadians(math.Mod(lst-tc.ha+24, 24)) // as cataloged: 0-24h
		ha, _ := m.WithRA(ra, ts)()
		if math.Abs(radiansToHours(ha)-tc.ha) > 1e-6 {
			t.Errorf("got %fh, want %fh", radiansToHours(ha), tc.ha)
		}
		if got := m.HourAngle(ra, ts); got != tc.want {
			t.Errorf("got %s, want %s", got, tc.want)
		}
	}
}

// fakeUART records what's written to the motor.
type fakeUART struct{ writes [][]byte }

func (f *fakeUART) Read(p []byte) (int, error) { return 0, nil }
func (f *fakeUART) Write(p []byte) (int, error) {
	f.writes = append(f.writes, append([]byte{}, p...))
	return len(p), nil
}
func (f *fakeUART) ResetInputBuffer() error            { return nil }
func (f *fakeUART) ResetOutputBuffer() error           { return nil }
func (f *fakeUART) SetReadTimeout(time.Duration) error { return nil }

// A short goto from tracking has to leave 256 microsteps before it moves:
// the firmware counts full steps.
func TestShortSlewFromTracking(t *testing.T) {
	uart := &fakeUART{}
	r := RA{
		lock:       &sync.Mutex{},
		motor:      tmc2209.New(uart, 0, 200, 256),
		microsteps: 256,
		state:      Tracking,
		start:      time.Now(),
		gearRatio:  raGearRatio,
		west:       west,
	}

	steps, err := r.slew(degreesToRadians(1), time.Now())
	if err != nil {
		t.Fatal(err)
	}
	if steps == 0 || steps > 100 {
		t.Fatalf("not a short move: %d steps", steps)
	}

	r.listen(gpiocdev.LineEvent{}) // start
	if len(uart.writes) < 2 {
		t.Fatalf("got %d writes", len(uart.writes))
	}
	first := uart.writes[0]
	if first[2] != tmc2209.CHOPCONF|0x80 || first[3]&0x0f != 8 { // MRES 8: full steps
		t.Errorf("first write isn't a switch to full steps: %x", first)
	}

	uart.writes = nil
	r.listen(gpiocdev.LineEvent{}) // stop
	if r.state != Tracking || r.microsteps != 256 || uart.writes[0][3]&0x0f != 0 {
		t.Errorf("not back to tracking at 256 microsteps: state %d, %d, %x", r.state, r.microsteps, uart.writes[0])
	}
}

// pointing is where the scope ends up for a pair of axis angles, worked out
// by turning vectors: x is the meridian on the equator, y is due west, z is
// the pole.
func pointing(raAngle, decAngle float64) [3]float64 {
	y, z := math.Sin(decAngle), math.Cos(decAngle) // home, then Dec swings it west
	return [3]float64{-y * math.Sin(raAngle), y * math.Cos(raAngle), z}
}

func TestAxes(t *testing.T) {
	const deg = math.Pi / 180
	for h := -179.0; h < 180; h += 7 {
		for d := -45.0; d <= 85; d += 10 {
			want := [3]float64{math.Cos(d*deg) * math.Cos(h*deg), math.Cos(d*deg) * math.Sin(h*deg), math.Sin(d * deg)}
			check := func(name string, ra, dec float64) {
				got := pointing(ra, dec)
				for i := range got {
					if math.Abs(got[i]-want[i]) > 1e-9 {
						t.Fatalf("%s: ha %f dec %f: got %v, want %v", name, h, d, got, want)
					}
				}
			}

			ra, dec := axes(h*deg, d*deg)
			check("axes", ra, dec)
			if math.Abs(ra) > math.Pi/2+1e-9 {
				t.Errorf("ha %f: counterweight up: ra axis at %f°", h, ra/deg)
			}

			for now := -100.0; now <= 100; now += 10 {
				ra, dec := nearestAxes(h*deg, d*deg, now*deg)
				check("nearestAxes", ra, dec)
				if math.Abs(ra-now*deg) > math.Pi/2+1e-9 {
					t.Errorf("ha %f: ra axis at %f°, not near %f°", h, ra/deg, now)
				}
			}
		}
	}
}

// After tracking a star for an hour, a goto to the same star shouldn't move,
// and tracking has to turn the same way as a slew to the west.
func TestTrackingAgreesWithSlewing(t *testing.T) {
	for _, dir := range []float64{west, east} {
		hourAgo := time.Now().Add(-time.Hour)
		m := Mount{ra: RA{lock: &sync.Mutex{}, gearRatio: raGearRatio, west: dir, longitude: -105}}
		star := hoursToRadians(math.Mod(m.LocalSiderealTime(hourAgo)-2+24, 24)) // 2h west

		ha, _ := m.WithRA(star, hourAgo)()
		m.ra.angle, _ = axes(ha, 0)
		m.ra.start = hourAgo
		m.ra.state = Tracking

		ha, ts := m.WithRA(star, time.Now())()
		angle, _ := axes(ha, 0)
		steps, err := m.ra.slew(angle, ts)
		if err != nil {
			t.Fatal(err)
		}
		if steps != 0 {
			t.Errorf("direction %f: moved %d steps", dir, steps)
		}

		if _, err := m.ra.slew(m.ra.angle+0.5, time.Now()); err != nil {
			t.Fatal(err)
		}
		if m.ra.direction*m.ra.trackingSpeed() <= 0 {
			t.Errorf("direction %f: tracking and slewing west disagree", dir)
		}
	}
}

func TestStopKeepsTrackedPosition(t *testing.T) {
	lock := &sync.Mutex{}
	m := Mount{
		ra:  RA{lock: lock, state: Tracking, start: time.Now().Add(-time.Hour)},
		dec: Declination{lock: lock, state: Idle},
	}
	if err := m.Stop(); err != nil {
		t.Fatal(err)
	}
	if got := m.ra.position(time.Now()) * 180 / math.Pi; math.Abs(got-15.04) > 0.01 {
		t.Errorf("got %f°, want 15.04°", got)
	}
}

func TestGotoNeedsDirections(t *testing.T) {
	m := Mount{ra: RA{lock: &sync.Mutex{}, west: west}}
	if err := m.Goto(m.WithHA(10, time.Now()), 0); err == nil {
		t.Error("goto went ahead without a Dec direction")
	}
}

// An axis that's already there gets no toggles from the firmware, so it can't
// be left waiting for them.
func TestZeroStepGoto(t *testing.T) {
	for _, from := range []state{Idle, Tracking} {
		uart := &fakeUART{}
		lock := &sync.Mutex{}
		ts := time.Now()
		ra, dec := axes(degreesToRadians(30), degreesToRadians(20))
		m := Mount{ // no port: sending to the firmware would panic
			ra: RA{lock: lock, motor: tmc2209.New(uart, 0, 200, 1), state: from, angle: ra, start: ts,
				gearRatio: raGearRatio, west: west},
			dec: Declination{lock: lock, motor: tmc2209.New(uart, 1, 200, 1), state: Idle, angle: dec,
				gearRatio: decGearRatio, west: west},
		}

		if err := m.Goto(m.WithHA(30, ts), degreesToRadians(20)); err != nil {
			t.Fatal(err)
		}
		if m.ra.state != Tracking || m.dec.state != Idle || m.busy() {
			t.Errorf("from %d: ra state %d, dec state %d", from, m.ra.state, m.dec.state)
		}
		if from == Idle && len(uart.writes) == 0 {
			t.Error("tracking didn't start")
		}
		if from == Tracking && len(uart.writes) != 0 {
			t.Errorf("tracking was disturbed: %x", uart.writes)
		}
	}
}

// fakePort records what's sent to the firmware.
type fakePort struct {
	serial.Port
	writes int
	err    error
}

func (f *fakePort) Write(p []byte) (int, error) {
	f.writes++
	return len(p), f.err
}

func testMount(ra state) (*Mount, *fakePort, *fakeUART, *fakeUART) {
	port, raUART, decUART := &fakePort{}, &fakeUART{}, &fakeUART{}
	lock := &sync.Mutex{}
	return &Mount{
		port: port,
		ra: RA{lock: lock, motor: tmc2209.New(raUART, 0, 200, 1), microsteps: 1, state: ra, start: time.Now(),
			gearRatio: raGearRatio, west: west},
		dec: Declination{lock: lock, motor: tmc2209.New(decUART, 1, 200, 1), state: Idle,
			gearRatio: decGearRatio, west: west},
	}, port, raUART, decUART
}

// velocity is the last speed written to a motor.
func (f *fakeUART) velocity(t *testing.T) int32 {
	t.Helper()
	for i := len(f.writes) - 1; i >= 0; i-- {
		if w := f.writes[i]; w[2] == tmc2209.VACTUAL|0x80 {
			return int32(uint32(w[3])<<24 | uint32(w[4])<<16 | uint32(w[5])<<8 | uint32(w[6]))
		}
	}
	t.Fatal("no speed written")
	return 0
}

func TestDoubleGoto(t *testing.T) {
	m, port, _, _ := testMount(Idle)
	errs := make(chan error, 2)
	for range 2 {
		go func() { errs <- m.Goto(m.WithHA(30, time.Now()), 0) }()
	}
	if a, b := <-errs, <-errs; (a == nil) == (b == nil) {
		t.Errorf("want one goto refused: %v, %v", a, b)
	}
	if port.writes != 1 {
		t.Errorf("sent %d messages", port.writes)
	}
	if m.ra.state != Ready || m.dec.state != Ready {
		t.Errorf("states: ra %d, dec %d", m.ra.state, m.dec.state)
	}
	if err := m.Move("dec", 0.1); err == nil {
		t.Error("jogged while waiting to slew")
	}
}

func TestGotoSendFails(t *testing.T) {
	m, port, _, _ := testMount(Tracking)
	port.err = errors.New("unplugged")
	if err := m.Goto(m.WithHA(30, time.Now()), 0); err == nil {
		t.Fatal("want an error")
	}
	if m.busy() || m.ra.state != Tracking || m.ra.angle != 0 || m.dec.angle != 0 {
		t.Errorf("not back to where it was: %+v, %+v", m.ra, m.dec)
	}
}

func startNudging(t *testing.T, m *Mount, axis string) chan error {
	t.Helper()
	done := make(chan error, 1)
	go func() { done <- m.Nudge(axis, 10) }()
	for range 100 {
		time.Sleep(5 * time.Millisecond)
		m.ra.lock.Lock()
		started := m.nudge != nil
		m.ra.lock.Unlock()
		if started {
			return done
		}
	}
	t.Fatal("nudge didn't start")
	return nil
}

func TestNudgeGoesBackToTracking(t *testing.T) {
	t.Parallel()
	m, _, ra, _ := testMount(Tracking)
	m.ra.microsteps = 256
	m.ra.motor.Microsteps(256)
	done := startNudging(t, m, "ra")

	if err := m.Goto(m.WithHA(30, time.Now()), 0); err == nil {
		t.Error("goto went ahead during a nudge")
	}
	if err := m.Nudge("dec", 10); err == nil {
		t.Error("nudged twice at once")
	}
	if err := <-done; err != nil {
		t.Fatal(err)
	}
	if got, want := ra.velocity(t), int32(m.ra.trackingSpeed()/0.715*200*256); got != want || want == 0 {
		t.Errorf("speed %d, want %d", got, want)
	}
	if m.nudge != nil {
		t.Error("still nudging")
	}
}

func TestStopEndsNudge(t *testing.T) {
	t.Parallel()
	m, _, ra, _ := testMount(Tracking)
	done := startNudging(t, m, "ra")
	if err := m.Stop(); err != nil {
		t.Fatal(err)
	}
	n := len(ra.writes)
	if err := <-done; err != nil {
		t.Fatal(err)
	}
	if ra.velocity(t) != 0 || len(ra.writes) != n || m.ra.state != Idle {
		t.Errorf("moved after Stop: speed %d", ra.velocity(t))
	}
}

func TestJogTakesOverNudge(t *testing.T) {
	t.Parallel()
	m, _, _, dec := testMount(Idle)
	done := startNudging(t, m, "dec")
	if err := m.Move("dec", 0.5); err != nil {
		t.Fatal(err)
	}
	if err := <-done; err != nil {
		t.Fatal(err)
	}
	hz := 0.5
	if got := dec.velocity(t); got != int32(hz/0.715*200) {
		t.Errorf("the end of the nudge stopped the jog: speed %d", got)
	}
}

func TestNewIsIdle(t *testing.T) {
	m, err := New("", 40, -105, 23, 24)
	if err != nil {
		t.Fatal(err)
	}
	if m.busy() {
		t.Errorf("busy before doing anything: ra %d, dec %d", m.ra.state, m.dec.state)
	}
}

// However many gotos there have been, the mount is within half a step of the
// last target, and knows where it is.
func TestRoundingDoesntBuildUp(t *testing.T) {
	ra := RA{state: Idle, gearRatio: raGearRatio, west: west}
	dec := Declination{state: Idle, gearRatio: decGearRatio, west: west}
	raStep, decStep := stepsToRadians(1, raGearRatio), stepsToRadians(1, decGearRatio)

	var raSteps, decSteps float64 // what the motors were told, added up
	for i := range 1000 {
		raTarget, decTarget := 1.4*math.Sin(float64(i+1)*1.7), 2*math.Sin(float64(i+1)*2.3)

		n, err := ra.slew(raTarget, time.Now())
		if err != nil {
			t.Fatal(err)
		}
		raSteps += float64(n) * ra.direction
		raTarget += sidereal(slewTime(n)) // where it will be on arrival

		n, err = dec.slew(decTarget)
		if err != nil {
			t.Fatal(err)
		}
		decSteps += float64(n) * dec.direction

		if math.Abs(raSteps*raStep-raTarget) > raStep*0.501 || math.Abs(decSteps*decStep-decTarget) > decStep*0.501 {
			t.Fatalf("goto %d: off by %f ra steps, %f dec steps", i, raSteps-raTarget/raStep, decSteps-decTarget/decStep)
		}
		if math.Abs(raSteps*raStep-ra.angle) > 1e-9 || math.Abs(decSteps*decStep-dec.angle) > 1e-9 {
			t.Fatalf("goto %d: lost track of the position", i)
		}
	}
}
