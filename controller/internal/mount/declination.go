package mount

import (
	"log"
	"math"
	"sync"

	"github.com/cswank/tmc2209"
	"github.com/warthog618/go-gpiocdev"
)

type (
	Declination struct {
		lock    *sync.Mutex
		motor   *tmc2209.Motor
		line    *gpiocdev.Line
		address int
		state   state
		// angle is the axis angle in radians: 0 at the pole, positive toward
		// the west when the mount is at home
		angle float64
		// west is the sign of the motor speed that turns the axis positive
		west       float64
		direction  float64
		speed      float64 // for a long slew, before it slows down
		microsteps int
		gearRatio  float64
	}
)

// TODO: make sure motor always moves back across local meridian when slewing
//
// slew gets ready to turn to angle and returns the steps for the firmware to
// count; the caller holds the lock.
func (d *Declination) slew(angle float64) (uint16, error) {
	r := angle - d.angle

	if r < 0 {
		d.direction = -d.west
		r *= -1
	} else {
		d.direction = d.west
	}

	steps := d.radsToSteps(r)
	if steps == 0 { // already there: the firmware won't toggle for this axis
		d.state = Idle
		return 0, nil
	}

	// where the steps really end up, so what rounding left over isn't lost
	d.angle += math.Copysign(stepsToRadians(steps, d.gearRatio), angle-d.angle)
	if steps <= 100 { // the firmware only sends a slow-down for moves over 100
		d.state = Slew
	} else {
		d.state = Ready
		d.speed = slewSpeed(steps)
	}

	return steps, nil
}

func (d *Declination) listen(evt gpiocdev.LineEvent) {
	d.lock.Lock()

	switch d.state {
	case Ready:
		d.state++
		if err := ramp(d.lock, d.motor, d.speed*d.direction, func() bool { return d.state == Slew }); err != nil {
			log.Printf("error starting motor: %s", err)
		}
	case Slew:
		d.state++
		if err := ramp(d.lock, d.motor, 1*d.direction, func() bool { return d.state == SlowSlew }); err != nil {
			log.Printf("error slowing down motor: %s", err)
		}
	default:
		d.state = Idle
		if err := d.motor.Set(0); err != nil {
			log.Printf("error stopping motor: %s", err)
		}
	}

	d.lock.Unlock()
}

func (d Declination) radsToSteps(r float64) uint16 {
	return radiansToSteps(r, d.gearRatio)
}
