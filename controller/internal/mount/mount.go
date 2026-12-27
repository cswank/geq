package mount

import (
	"encoding/binary"
	"fmt"
	"log"
	"math"
	"sync"
	"time"

	"github.com/cswank/tmc2209"
	"github.com/warthog618/go-gpiocdev"
	"go.bug.st/serial"
)

type (
	Mount struct {
		port     serial.Port
		latitude float64
		ra       RA
		dec      Declination

		// nudge is the one in progress, or nil
		nudge *nudge

		// route is what's left of a goto that takes more than one slew, or nil
		route *route

		// lost is set when a Stop cuts a slew short: the axes are somewhere
		// along the way, and nothing knows where until a Home or a Sync
		lost bool

		// settled is when the firmware will have given up on a slew that
		// Stop cut short and sent its last toggles
		settled time.Time
	}

	nudge struct {
		axis string
	}

	message struct {
		Sync             uint8
		Address          uint8
		RASteps          uint16
		DeclinationSteps uint16
		CRC              uint8
	}

	state int
)

const (
	Idle     state = -1
	Ready    state = 0
	Slew     state = 1
	SlowSlew state = 2
	Tracking state = 3

	raMotorAddress  = 0
	decMotorAddress = 1

	// motor revolutions per axis revolution (see cad/)
	raGearRatio  = 100.0       // CSF-17-100, motor coupled straight to the wave generator
	decGearRatio = 100.0 * 3.0 // CSF-17-100 behind a 20T:60T GT2 belt

	// Which way each motor turns the scope at a positive speed.  It depends
	// on the coil wiring as well as the gears, so it has to be observed: with
	// the mount at home (counterweight down, scope at the pole) press + for
	// the axis on the setup page and put what the scope does here, west or
	// east.  Jogs and nudges ignore these, so the test always reads the same.
	//   RA:  west is counterclockwise around the polar axis, looking north
	//   Dec: the side the scope swings down toward
	raDirection  = unknown
	decDirection = unknown

	unknown = 0.0
	west    = 1.0
	east    = -1.0

	// Travel limits, in degrees (see limits.go).  raLimit is how far the RA
	// axis may turn from home; at 90 the counterweight shaft is level, and past
	// it the scope hangs below it, closer to the tripod.  horizon is the lowest
	// altitude the scope may point at.
	raLimit = 95.0
	horizon = 0.0

	// nudgeTime is how long a nudge takes, whatever its size
	nudgeTime = time.Second

	// rampStep is the time between the speeds of a ramp
	rampStep = 50 * time.Millisecond

	// settleTime is how long after a mid-slew Stop the firmware might still
	// be counting: its stall_ms (firmware/src/main.zig) plus the motors
	// ramping down
	settleTime = 2 * time.Second
)

func New(device string, lat, lon float64, raPin, decPin int) (*Mount, error) {
	mode := &serial.Mode{
		BaudRate: 115200,
		DataBits: 8,
		Parity:   serial.NoParity,
		StopBits: serial.OneStopBit,
	}

	var (
		err      error
		port     serial.Port
		raMotor  *tmc2209.Motor
		decMotor *tmc2209.Motor
	)
	if device != "" {
		port, err = serial.Open(device, mode)
		if err != nil {
			log.Fatalf("unable to open serial port: %s", err)
		}

		raMotor = tmc2209.New(port, raMotorAddress, 200, 1)
		if err := raMotor.Setup(tmc2209.SpreadCycle()...); err != nil {
			log.Fatal(err)
		}

		decMotor = tmc2209.New(port, decMotorAddress, 200, 1)
		if err := decMotor.Setup(tmc2209.SpreadCycle()...); err != nil {
			log.Fatal(err)
		}
	}

	var lock sync.Mutex

	m := Mount{
		port:     port,
		latitude: lat,
		ra:       RA{lock: &lock, motor: raMotor, state: Idle, longitude: lon, gearRatio: raGearRatio, west: raDirection},
		dec:      Declination{lock: &lock, motor: decMotor, state: Idle, gearRatio: decGearRatio, west: decDirection},
	}

	if device != "" {
		m.ra.line, err = gpiocdev.RequestLine("gpiochip0", raPin, gpiocdev.WithPullUp, gpiocdev.WithBothEdges, gpiocdev.WithEventHandler(m.ra.listen))
		if err != nil {
			return nil, err
		}

		m.dec.line, err = gpiocdev.RequestLine("gpiochip0", decPin, gpiocdev.WithPullUp, gpiocdev.WithBothEdges, gpiocdev.WithEventHandler(m.dec.listen))
		if err != nil {
			return nil, err
		}
	}

	if device != "" {
		go m.watch()
	}

	return &m, nil
}

func (m *Mount) Coordinates(lat, lon float64) {
	m.latitude = lat
	m.ra.longitude = lon
}

func (m *Mount) GetCoordinates() (float64, float64) {
	return m.latitude, m.ra.longitude
}

// Move jogs an axis at hz (motor revolutions per second).  If RA is
// tracking the jog rides on top of it, so hz 0 goes back to tracking.  Like
// nudges, jogs aren't counted in the mount's position.
func (m *Mount) Move(axis string, hz float64) error {
	m.ra.lock.Lock()
	defer m.ra.lock.Unlock()

	if m.busy() {
		return fmt.Errorf("refusing to jog while the mount is slewing")
	}

	motor, _, base := m.axis(axis)
	if motor == nil {
		return fmt.Errorf("no %s motor", axis)
	}

	if m.nudge != nil && m.nudge.axis == axis {
		m.nudge = nil // the jog takes over
	}

	return motor.Move(base + hz)
}

// Stop stops both axes, tracking included.  If they were slewing, the
// firmware gives up counting once the motors stop and sends its remaining
// toggles; the mount stays busy until then so nothing reads them as its own.
// It also loses track of where it is, and Goto refuses until a Home or a Sync.
func (m *Mount) Stop() error {
	m.ra.lock.Lock()
	defer m.ra.lock.Unlock()

	m.nudge = nil
	if m.busy() {
		m.settled = time.Now().Add(settleTime)
	}
	m.route = nil
	if m.ra.state.slewing() || m.dec.state.slewing() {
		m.lost = true
	}

	m.ra.angle = m.ra.position(time.Now()) // keep what it tracked
	m.ra.state = Idle
	m.dec.state = Idle
	for _, motor := range []*tmc2209.Motor{m.ra.motor, m.dec.motor} {
		if motor == nil {
			continue
		}
		if err := motor.Move(0); err != nil {
			return err
		}
	}

	return nil
}

func (m Mount) WithRA(ra float64, ts time.Time) func() (float64, time.Time) {
	return func() (float64, time.Time) {
		return hoursToRadians(wrapHours(m.ra.localSiderealTime(ts) - radiansToHours(ra))), ts
	}
}

func (m Mount) WithHA(ha float64, ts time.Time) func() (float64, time.Time) {
	return func() (float64, time.Time) {
		return degreesToRadians(ha), ts
	}
}

// Home tells the mount that it's at the home position (counterweight down,
// scope pointing at the pole: both axes at 0) and stops both axes.
func (m *Mount) Home() error {
	m.ra.lock.Lock()
	defer m.ra.lock.Unlock()

	if m.busy() {
		return fmt.Errorf("refusing to set home while the mount is slewing")
	}
	if m.nudge != nil {
		return fmt.Errorf("refusing to set home during a nudge")
	}

	for _, motor := range []*tmc2209.Motor{m.ra.motor, m.dec.motor} {
		if motor == nil {
			continue
		}
		if err := motor.Move(0); err != nil {
			return err
		}
	}

	m.ra.state = Idle
	m.ra.angle = 0
	m.ra.start = time.Now()
	m.dec.state = Idle
	m.dec.angle = 0
	m.lost = false
	return nil
}

// Sync tells the mount that it's pointing at ra and dec, without moving it.
// Tracking, if it's on, carries on from here.  Every point can be reached
// from either side of the pier; Sync takes the one that's nearer to where the
// mount thinks it is, or if it's lost, the one a Goto would (counterweight
// down).
func (m *Mount) Sync(ra func() (float64, time.Time), dec float64) error {
	ha, ts := ra()

	m.ra.lock.Lock()
	defer m.ra.lock.Unlock()

	if m.busy() {
		return fmt.Errorf("refusing to sync while the mount is slewing")
	}
	if m.nudge != nil {
		return fmt.Errorf("refusing to sync during a nudge")
	}

	now := m.ra.position(ts)
	if m.lost {
		now = 0
	}
	raAngle, decAngle := nearestAxes(ha, dec, now)
	log.Printf("sync: ra axis %f -> %f, dec axis %f -> %f", now, raAngle, m.dec.angle, decAngle)
	m.ra.angle = raAngle
	m.ra.start = ts
	m.dec.angle = decAngle
	m.lost = false
	return nil
}

// Nudge turns an axis by arcmin over nudgeTime and then goes back to what
// it was doing (tracking or stopped), unless a Stop or a jog took the axis
// over in the meantime.  Nudges aren't counted in the mount's position:
// they're for centering before a Home or a Sync.
func (m *Mount) Nudge(axis string, arcmin float64) error {
	n := &nudge{axis: axis}
	if err := m.locked(func() error { return m.startNudge(n, arcmin) }); err != nil {
		return err
	}

	time.Sleep(nudgeTime)
	return m.locked(func() error { return m.endNudge(n) })
}

// startNudge sets the axis moving; the caller holds the lock.
func (m *Mount) startNudge(n *nudge, arcmin float64) error {
	motor, gearRatio, base := m.axis(n.axis)
	switch {
	case motor == nil:
		return fmt.Errorf("no %s motor", n.axis)
	case m.nudge != nil:
		return fmt.Errorf("already nudging")
	case m.busy():
		return fmt.Errorf("refusing to nudge while the mount is slewing")
	}

	m.nudge = n
	revs := arcmin / (60 * 360) * gearRatio
	if err := motor.Move(base + revs/nudgeTime.Seconds()); err != nil {
		m.nudge = nil
		return err
	}
	return nil
}

// endNudge puts the axis back to what it was doing, if n is still what's
// moving it; the caller holds the lock.
func (m *Mount) endNudge(n *nudge) error {
	if m.nudge != n {
		return nil
	}

	m.nudge = nil
	motor, _, base := m.axis(n.axis)
	return motor.Move(base)
}

// axis returns an axis's motor, its gear ratio and the speed it runs at when
// nothing else is moving it; the caller holds the lock.
func (m *Mount) axis(name string) (motor *tmc2209.Motor, gearRatio, base float64) {
	switch name {
	case "ra":
		if m.ra.state == Tracking {
			base = m.ra.trackingSpeed()
		}
		return m.ra.motor, m.ra.gearRatio, base
	case "dec":
		return m.dec.motor, m.dec.gearRatio, 0
	}
	return nil, 0, 0
}

// busy is true while either axis is slewing or waiting for the firmware to
// start it, between the slews of a goto, or settling after a Stop cut a slew
// short; the caller holds the lock.
func (m *Mount) busy() bool {
	return m.ra.state.slewing() || m.dec.state.slewing() || m.route != nil || time.Now().Before(m.settled)
}

func (s state) slewing() bool {
	return s == Ready || s == Slew || s == SlowSlew
}

// slewSpeed is the speed of a slew, in motor revolutions per second.  A
// short one hasn't the room to get to full speed and back down.
func slewSpeed(steps uint16) float64 {
	if steps <= 200 {
		return 2
	}
	return 5
}

// ramp takes a motor to hz a step at a time.  The caller holds the lock; ramp
// lets go of it between steps, so that the other axis can start, slow down and
// stop when it has to.  It gives up if still turns false in the meantime (a
// Stop, say).
func ramp(lock *sync.Mutex, motor *tmc2209.Motor, hz float64, still func() bool) error {
	for i, step := range motor.Ramp(hz) {
		if i > 0 {
			lock.Unlock()
			time.Sleep(rampStep)
			lock.Lock()
			if !still() {
				return nil
			}
		}
		if err := motor.Set(step); err != nil {
			return err
		}
	}
	return nil
}

func (m *Mount) locked(f func() error) error {
	m.ra.lock.Lock()
	defer m.ra.lock.Unlock()
	return f()
}

// func (m Mount) WithSteps(steps float64, ts time.Time) func() (float64, time.Time) {
// 	return func() (float64, time.Time) {
// 		return rad(ha), ts
// 	}
// }

// Goto slews to a point and tracks it.  It returns once the mount is moving.
func (m *Mount) Goto(ra func() (float64, time.Time), dec float64) error {
	if m.ra.west == unknown || m.dec.west == unknown {
		return fmt.Errorf("refusing to goto object until raDirection and decDirection are set (mount.go)")
	}

	ha, ts := ra()

	// held until both axes are marked as slewing, so a second Goto can't slip
	// in behind the check
	m.ra.lock.Lock()
	defer m.ra.lock.Unlock()

	if m.busy() {
		return fmt.Errorf("refusing to goto object while the mount is slewing or stopping")
	}
	if m.nudge != nil {
		return fmt.Errorf("refusing to goto object during a nudge")
	}
	if m.lost {
		return fmt.Errorf("refusing to goto object: a slew was stopped partway, so the mount doesn't know where it's pointing. Set home, or center an object and sync on it")
	}

	if math.Abs(dec) > math.Pi/2 {
		return fmt.Errorf("refusing to goto a declination past the pole")
	}

	raAngle, decAngle := axes(ha, dec)
	if err := m.inTravel(raAngle, decAngle); err != nil {
		return fmt.Errorf("refusing to goto object: %w", err)
	}

	now := m.ra.position(time.Now())
	if m.clear(now, m.dec.angle, raAngle, decAngle) {
		return m.slew(raAngle, decAngle, ts)
	}

	log.Printf("going by way of the pole to stay above the horizon")
	if err := m.slew(now, 0, time.Now()); err != nil {
		return err
	}
	m.route = &route{ra: raAngle, dec: decAngle, start: ts}
	go m.follow(m.route)
	return nil
}

// slew starts both axes toward a pair of axis angles, right for time ts; the
// caller holds the lock.
func (m *Mount) slew(raAngle, decAngle float64, ts time.Time) error {
	raBefore, decBefore := m.ra, m.dec
	rSteps, err := m.ra.slew(raAngle, ts)
	if err != nil {
		return err
	}

	dSteps, err := m.dec.slew(decAngle)
	if err != nil {
		return err
	}

	log.Printf("ra axis: %f, dec axis: %f, ra steps: %d, dec steps: %d", raAngle, decAngle, rSteps, dSteps)
	if rSteps == 0 && dSteps == 0 {
		return nil
	}
	if err := m.count(rSteps, dSteps); err != nil {
		// nothing will move, so don't wait for it
		if rSteps != 0 {
			m.ra = raBefore
		}
		m.dec = decBefore
		return err
	}
	return nil
}

func (m *Mount) HourAngle(ra float64, ts time.Time) string {
	ha := wrapHours(m.ra.localSiderealTime(ts) - radiansToHours(ra))
	sign := ""
	if ha < 0 {
		sign = "-"
	}
	minutes := int(math.Abs(ha) * 60)

	return fmt.Sprintf("%s%02d:%02d", sign, minutes/60, minutes%60)
}

func (m Mount) LocalSiderealTime(ts time.Time) float64 {
	return m.ra.localSiderealTime(ts)
}

func (m Mount) Rad(deg float64) float64 {
	return degreesToRadians(deg)
}

// count sends the ra and decl steps to mcu that actually does the counting
func (m *Mount) count(ra, dec uint16) error {
	msg := message{
		Sync:             0x5,
		Address:          0x11,
		RASteps:          ra,
		DeclinationSteps: dec,
	}

	buf := make([]byte, 8) // pad to 8 bytes to match firmware's read chunk size
	_, err := binary.Encode(buf, binary.LittleEndian, msg)
	if err != nil {
		return err
	}

	var xor uint8
	for _, b := range buf[:len(buf)-1] {
		xor ^= b
	}
	buf[len(buf)-1] = xor

	_, err = m.port.Write(buf)
	return err

}

func (m Mount) Close() {
	m.port.Close()
	m.ra.line.Close()
	m.dec.line.Close()
}

func (m Mount) StepsToRads(axis string, s uint16) float64 {
	if axis == "ra" {
		return stepsToRadians(s, m.ra.gearRatio)
	}
	return stepsToRadians(s, m.dec.gearRatio)
}

// wrapHours brings an hour angle into [-12, 12): negative is east of the
// meridian, positive is west.
func wrapHours(h float64) float64 {
	return h - 24*math.Floor((h+12)/24)
}

// axes returns the axis angles that point the scope at hour angle ha and
// declination dec, with the counterweight no higher than the scope.
//
// Both angles are 0 at home.  There the Dec axis lies in the meridian plane,
// so turning it swings the scope from the pole down toward due west
// (positive) or due east (negative), 6h from the meridian; the RA axis,
// positive toward the west, supplies the rest.  Things west of the meridian
// are seen from the east side of the pier and the other way around.
func axes(ha, dec float64) (raAngle, decAngle float64) {
	ha = wrapRadians(ha)
	if ha >= 0 {
		return ha - math.Pi/2, math.Pi/2 - dec
	}
	return ha + math.Pi/2, dec - math.Pi/2
}

// nearestAxes is like axes, but picks the side of the pier that puts the RA
// axis nearest to raNow.
func nearestAxes(ha, dec, raNow float64) (raAngle, decAngle float64) {
	raAngle, decAngle = axes(ha, dec)
	turn := wrapRadians(raAngle - raNow)
	if math.Abs(turn) > math.Pi/2 { // the other side is half a turn away
		turn = wrapRadians(turn + math.Pi)
		decAngle = -decAngle
	}
	return raNow + turn, decAngle
}

func wrapRadians(r float64) float64 {
	return hoursToRadians(wrapHours(radiansToHours(r)))
}

func radiansToHours(r float64) float64 {
	return ((r / (2 * math.Pi)) * 24)
}

func hoursToRadians(h float64) float64 {
	return ((h / 24) * 2 * math.Pi)
}

func stepsToRadians(s uint16, gearRatio float64) float64 {
	return (float64(s) * 2 / (gearRatio * 200)) * (2 * math.Pi)
}

// radiansToSteps rounds to the nearest step the firmware can count.
func radiansToSteps(rads, gearRatio float64) uint16 {
	return uint16(math.Round(((rads / (2 * math.Pi)) * gearRatio * 200) / 2)) // divide by 2 because tmc2209 produces 2 index pulses per microstep
}

func degreesToRadians(d float64) float64 {
	return d * (math.Pi / 180)
}
