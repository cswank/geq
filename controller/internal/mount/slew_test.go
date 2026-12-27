package mount

import (
	"encoding/binary"
	"math"
	"sync"
	"testing"
	"time"

	"github.com/cswank/tmc2209"
	"github.com/warthog618/go-gpiocdev"
	"go.bug.st/serial"
)

// simMotor turns at whatever speed the driver was last told.
type simMotor struct {
	fakeUART
	lock       sync.Mutex
	velocity   float64
	microsteps float64
	revs       float64
	last       time.Time
}

func (s *simMotor) turned() float64 {
	s.lock.Lock()
	defer s.lock.Unlock()
	return s.advance()
}

func (s *simMotor) advance() float64 {
	now := time.Now()
	s.revs += s.velocity * 0.715 / 200 / s.microsteps * now.Sub(s.last).Seconds()
	s.last = now
	return s.revs
}

func (s *simMotor) Write(p []byte) (int, error) {
	s.lock.Lock()
	defer s.lock.Unlock()
	s.advance()
	switch value := binary.BigEndian.Uint32(p[3:]); p[2] {
	case tmc2209.VACTUAL | 0x80:
		s.velocity = float64(int32(value))
	case tmc2209.CHOPCONF | 0x80:
		s.microsteps = float64(int(256) >> (value >> 24 & 0xf))
	}
	return len(p), nil
}

// simPico counts simMotor's steps the way firmware/src/main.zig does.
type simPico struct {
	serial.Port
	ra, dec simAxis
}

type simAxis struct {
	motor  *simMotor
	listen func(gpiocdev.LineEvent)
}

func (f *simPico) Write(p []byte) (int, error) {
	f.ra.count(binary.LittleEndian.Uint16(p[2:]))
	f.dec.count(binary.LittleEndian.Uint16(p[4:]))
	return len(p), nil
}

func (f simAxis) count(target uint16) {
	if target == 0 {
		return
	}
	steps := float64(target)
	toggles := make(chan struct{}, 3)
	go func() {
		for range toggles {
			f.listen(gpiocdev.LineEvent{})
		}
	}()
	go func() {
		defer close(toggles)
		time.Sleep(100 * time.Millisecond)
		from := f.motor.turned()
		toggles <- struct{}{}
		wait := func(steps float64) {
			for math.Abs(f.motor.turned()-from)*100 < steps {
				time.Sleep(time.Millisecond)
			}
			toggles <- struct{}{}
		}
		if steps > 100 {
			wait(steps - 100)
		}
		wait(steps)
	}()
}

// Timed against a simulated motor: when RA arrives, the scope has to be on
// the star's position then, not its position when the goto was asked for.
func TestArrivesOnTheStar(t *testing.T) {
	for _, tc := range []struct {
		name string
		from float64 // degrees short of the star; negative is past it
	}{{"west", 40}, {"east", -40}, {"medium", 6}, {"short", 2}} {
		t.Run(tc.name, func(t *testing.T) {
			t.Parallel()
			motor := &simMotor{microsteps: 1, last: time.Now()}
			lock := &sync.Mutex{}
			m := &Mount{
				latitude: 40,
				ra: RA{lock: lock, motor: tmc2209.New(motor, 0, 200, 1), microsteps: 1, state: Idle,
					gearRatio: raGearRatio, west: west},
				dec: Declination{lock: lock, state: Idle, gearRatio: decGearRatio, west: west},
			}
			m.port = &simPico{ra: simAxis{motor, m.ra.listen}}

			// asked for a minute ago, to check that wait is made up too
			asked := time.Now().Add(-time.Minute)
			star, dec := axes(30*deg, 20*deg)
			m.ra.angle, m.dec.angle = star-tc.from*deg, dec
			began := m.ra.angle
			if err := m.Goto(m.WithHA(30, asked), 20*deg); err != nil {
				t.Fatal(err)
			}

			for range 400 {
				time.Sleep(25 * time.Millisecond)
				var done bool
				m.locked(func() error { done = !m.busy(); return nil })
				if done {
					break
				}
			}
			if m.ra.state != Tracking {
				t.Fatalf("never arrived: state %d", m.ra.state)
			}

			scope := began + motor.turned()/raGearRatio*2*math.Pi
			off := math.Abs(scope-star-sidereal(time.Since(asked))) / deg * 3600
			late := time.Since(m.ra.due) // includes up to 25 ms of polling
			t.Logf("off by %.0f″, arrived %s after due", off, late)

			// half a step is 65″; allow half a second (7″) on top
			if off > 65+8 {
				t.Errorf("off by %.0f″", off)
			}
			if late.Abs() > 500*time.Millisecond {
				t.Errorf("arrived %s after it was due", late)
			}
		})
	}
}

// Each axis has to slow down and stop on time whatever the other one is doing.
func TestAxesDontDelayEachOther(t *testing.T) {
	for _, tc := range []struct {
		name    string
		ra, dec int // steps
	}{
		{"together", 700, 700},
		{"dec slows as ra stops", 700, 760},
		{"ra slows as dec stops", 760, 700},
		{"ra slows as dec starts", 130, 700},
		{"just long enough to slow", 101, 101},
		{"a little longer", 115, 125},
	} {
		t.Run(tc.name, func(t *testing.T) {
			t.Parallel()
			ra := &simMotor{microsteps: 1, last: time.Now()}
			dec := &simMotor{microsteps: 1, last: time.Now()}
			lock := &sync.Mutex{}
			m := &Mount{
				ra: RA{lock: lock, motor: tmc2209.New(ra, 0, 200, 1), microsteps: 1, state: Ready,
					direction: 1, speed: slewSpeed(uint16(tc.ra)), gearRatio: raGearRatio, west: west},
				dec: Declination{lock: lock, motor: tmc2209.New(dec, 1, 200, 1), state: Ready,
					direction: 1, speed: slewSpeed(uint16(tc.dec)), gearRatio: decGearRatio, west: west},
			}
			m.port = &simPico{ra: simAxis{ra, m.ra.listen}, dec: simAxis{dec, m.dec.listen}}
			if err := m.count(uint16(tc.ra), uint16(tc.dec)); err != nil {
				t.Fatal(err)
			}

			busy := true
			for i := 0; i < 400 && busy; i++ {
				time.Sleep(25 * time.Millisecond)
				m.locked(func() error { busy = m.busy(); return nil })
			}
			if busy {
				t.Fatal("never stopped")
			}

			raOver, decOver := ra.turned()*100-float64(tc.ra), dec.turned()*100-float64(tc.dec)
			t.Logf("overshoot: ra %.1f steps, dec %.1f steps", raOver, decOver)
			if raOver > 3 || decOver > 3 {
				t.Errorf("overshoot: ra %.1f steps, dec %.1f steps", raOver, decOver)
			}
		})
	}
}

// A Stop while a motor is still speeding up has to win.
func TestStopDuringRamp(t *testing.T) {
	t.Parallel()
	m, _, ra, dec := testMount(Idle)
	m.ra.state, m.ra.direction, m.ra.speed = Ready, 1, 5
	m.dec.state, m.dec.direction, m.dec.speed = Ready, -1, 5
	var ramps sync.WaitGroup
	ramps.Go(func() { m.ra.listen(gpiocdev.LineEvent{}) })
	ramps.Go(func() { m.dec.listen(gpiocdev.LineEvent{}) })
	time.Sleep(120 * time.Millisecond)
	if err := m.Stop(); err != nil {
		t.Fatal(err)
	}
	ramps.Wait()
	if ra.velocity(t) != 0 || dec.velocity(t) != 0 {
		t.Errorf("still turning: ra %d, dec %d", ra.velocity(t), dec.velocity(t))
	}
}
