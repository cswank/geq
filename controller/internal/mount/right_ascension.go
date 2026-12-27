package mount

import (
	"log"
	"math"
	"sync"
	"time"

	"github.com/cswank/tmc2209"
	"github.com/warthog618/go-gpiocdev"
)

const (
	j1970       float64 = 2440587.5
	siderealDay float64 = 86164.0905 // seconds
)

type (
	RA struct {
		lock       *sync.Mutex
		motor      *tmc2209.Motor
		line       *gpiocdev.Line
		longitude  float64
		state      state
		direction  float64
		speed      float64 // for a long slew, before it slows down
		microsteps int
		gearRatio  float64

		// west is the sign of the motor speed that turns the axis west
		west float64

		// start is the time at which tracking began
		start time.Time
		// due is when a slew should arrive
		due time.Time
		// angle is the axis angle in radians, at start if it's tracking: 0 at
		// home (counterweight down), positive toward the west
		angle float64
	}
)

// slew gets ready to turn to angle and returns the steps for the firmware to
// count; the caller holds the lock.  angle is right at time t, and the sky
// keeps turning, so it aims for where that will have got to on arrival.
func (r *RA) slew(angle float64, t time.Time) (uint16, error) {
	start := time.Now()
	now := r.position(start)

	var due time.Time
	target := angle + sidereal(start.Sub(t))
	for range 3 { // the slew's length depends on the target, a little
		due = start.Add(slewTime(r.radsToSteps(math.Abs(target - now))))
		target = angle + sidereal(due.Sub(t))
	}
	angle = target
	rads := angle - now

	if rads < 0 {
		r.direction = -r.west
		rads *= -1
	} else {
		r.direction = r.west
	}

	steps := r.radsToSteps(rads)
	log.Printf("ra: current angle: %f, angle: %f, radians: %f, steps: %d, direction: %f\n", now, angle, rads, steps, r.direction)

	if steps == 0 { // already there: the firmware won't toggle for this axis
		if r.state == Tracking {
			return 0, nil
		}
		return 0, r.track()
	}

	// where the steps really end up, so what rounding left over isn't lost
	r.angle = now + math.Copysign(stepsToRadians(steps, r.gearRatio), angle-now)
	r.due = due

	if steps <= 100 { // the firmware only sends a slow-down for moves over 100
		r.state = Slew
	} else {
		r.state = Ready
		r.speed = slewSpeed(steps)
	}

	return steps, nil
}

func (r RA) radsToSteps(rads float64) uint16 {
	return radiansToSteps(rads, r.gearRatio)
}

// position is the axis angle at t, counting what it has tracked since start.
func (r RA) position(t time.Time) float64 {
	if r.state != Tracking {
		return r.angle
	}
	return r.angle + sidereal(t.Sub(r.start))
}

// slewTime is about how long it takes to start, count off steps and start
// tracking.  It follows listen, ramp and the firmware (which waits for 100 ms
// of quiet before it acts on a message, and slows down 100 steps from the end).
func slewTime(steps uint16) time.Duration {
	const (
		overhead = 0.1 + 0.01   // the firmware's wait, then the change to tracking
		step     = 0.004 + 0.05 // the driver's write, then rampStep
	)

	var seconds float64
	revs := float64(steps) / 100
	switch {
	case steps == 0:
		return 0
	case steps <= 100: // all at 1 rev/s
		seconds = overhead + revs
	default: // up to speed, then the last revolution slowing to 1 rev/s
		speed := slewSpeed(steps)
		var up, down float64 // revolutions spent ramping
		for hz := 1.0; hz < speed; hz++ {
			up += hz * step
			if hz > 1 {
				down += hz * step
			}
		}
		seconds = overhead + (speed-1)*step + max(0, revs-1-up)/speed + (speed-2)*step + (1 - down)
	}
	return time.Duration(seconds * float64(time.Second))
}

// sidereal is how far the sky turns in d, in radians.
func sidereal(d time.Duration) float64 {
	return 2 * math.Pi * d.Seconds() / siderealDay
}

// trackingSpeed is the motor speed, in revolutions per second, that turns
// the RA axis west once per sidereal day.
func (r RA) trackingSpeed() float64 {
	return r.west * r.gearRatio / siderealDay
}

func (r RA) localSiderealTime(datetime time.Time) float64 {
	gst := greenwichSiderealTime(datetime)

	d := (gst + r.longitude/15.0) / 24.0
	d -= math.Floor(d)
	if d < 0 {
		d += 1
	}

	return 24.0 * d
}

// track starts tracking from the current angle; the caller holds the lock.
func (r *RA) track() error {
	r.state = Tracking
	r.start = time.Now()
	if err := r.setMicrosteps(256); err != nil {
		return err
	}
	if err := r.motor.Set(r.trackingSpeed()); err != nil {
		return err
	}
	r.start = time.Now()
	return nil
}

func (r *RA) listen(evt gpiocdev.LineEvent) {
	r.lock.Lock()

	switch r.state {
	case Ready:
		r.state++
		if err := r.setMicrosteps(1); err != nil {
			log.Printf("error setting microsteps: %s", err)
		}
		if err := ramp(r.lock, r.motor, r.speed*r.direction, func() bool { return r.state == Slew }); err != nil {
			log.Printf("error starting motor: %s", err)
		}
	case Slew:
		r.state++
		// short moves start here, maybe straight from tracking
		if err := r.setMicrosteps(1); err != nil {
			log.Printf("error setting microsteps: %s", err)
		}
		if err := ramp(r.lock, r.motor, 1*r.direction, func() bool { return r.state == SlowSlew }); err != nil {
			log.Printf("error slowing down motor: %s", err)
		}
	case SlowSlew:
		if err := r.track(); err != nil {
			log.Printf("error tracking motor: %s", err)
		}
		// each second is 15″ of pointing error: see slewTime
		log.Printf("ra: arrived %.1fs after it was due", time.Since(r.due).Seconds())
	default:
		r.state = Idle
		if err := r.motor.Set(0); err != nil {
			log.Printf("error stopping motor: %s", err)
		}
	}

	r.lock.Unlock()
}

// setMicrosteps changes the motor's microstepping if it isn't already ms;
// the caller holds the lock.
func (r *RA) setMicrosteps(ms int) error {
	if r.microsteps == ms {
		return nil
	}
	if err := r.motor.Microsteps(uint32(ms)); err != nil {
		return err
	}
	r.microsteps = ms
	return nil
}

func greenwichSiderealTime(datetime time.Time) float64 {
	datetime = datetime.UTC() // the year, month and day below have to be UTC's
	jd := julianDate(datetime)
	jd0 := julianDate(time.Date(datetime.Year(), 1, 0, 0, 0, 0, 0, time.UTC))
	t := (jd0 - 2415020.0) / 36525
	besselianStarYear := 24.0 - (6.6460656 + 2400.051262*t + 0.00002581*math.Pow(t, 2)) + float64(24*(datetime.Year()-1900))
	t0 := 0.0657098*math.Floor(jd-jd0) - besselianStarYear
	ut := (float64(datetime.UnixMilli()) - float64(time.Date(datetime.Year(), datetime.Month(), datetime.Day(), 0, 0, 0, 0, time.UTC).UnixMilli())) / 3600000
	a := ut * 1.002737909
	gst := math.Mod(t0+a, 24)

	if gst < 0 {
		gst += 24
	}

	return math.Mod(gst, 24)
}

func julianDate(datetime time.Time) float64 {
	var time int64 = datetime.UTC().UnixNano() / 1e6
	return float64(time)/86400000.0 + j1970
}
