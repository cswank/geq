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
		ra:       RA{lock: &lock, motor: raMotor, state: Idle, ha: 0, longitude: lon, gearRatio: raGearRatio},
		dec:      Declination{dec: math.Pi / 2, lock: &lock, motor: decMotor, gearRatio: decGearRatio},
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

	return &m, nil
}

func (m *Mount) Coordinates(lat, lon float64) {
	m.latitude = lat
	m.ra.longitude = lon
}

func (m *Mount) GetCoordinates() (float64, float64) {
	return m.latitude, m.ra.longitude
}

func (m *Mount) Move(axis string, hz float64) error {
	switch axis {
	case "ra":
		m.ra.state = Ready
		return m.ra.motor.Move(hz)
	case "dec":
		m.dec.state = Ready
		return m.dec.motor.Move(hz)
	}

	return nil
}

func (m Mount) WithRA(ra float64, ts time.Time) func() (float64, time.Time) {
	return func() (float64, time.Time) {
		return hoursToRadians(m.ra.localSiderealTime(ts)) - ra, ts
	}
}

func (m Mount) WithHA(ha float64, ts time.Time) func() (float64, time.Time) {
	return func() (float64, time.Time) {
		return degreesToRadians(ha), ts
	}
}

// func (m Mount) WithSteps(steps float64, ts time.Time) func() (float64, time.Time) {
// 	return func() (float64, time.Time) {
// 		return rad(ha), ts
// 	}
// }

func (m *Mount) Goto(ra func() (float64, time.Time), dec float64) error {
	if m.ra.slewing() || m.dec.slewing() {
		return fmt.Errorf("refusing to goto object while the mount is slewing")
	}

	ha, ts := ra()
	rSteps, err := m.ra.slew(ha, ts)
	if err != nil {
		return err
	}

	dSteps, err := m.dec.slew(dec)
	if err != nil {
		return err
	}

	log.Printf("ha: %f, ra steps: %d, dec steps: %d, dec: %f", ha, rSteps, dSteps, dec)
	return m.count(rSteps, dSteps)
}

func (m *Mount) HourAngle(ra float64, ts time.Time) string {
	ha := m.ra.localSiderealTime(ts) - radiansToHours(ra)
	hah := math.Floor(ha)
	ham := (ha - hah) * 60

	return fmt.Sprintf("%02d:%02d", int(hah), int(ham))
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

func radiansToHours(r float64) float64 {
	return ((r / (2 * math.Pi)) * 24)
}

func hoursToRadians(h float64) float64 {
	return ((h / 24) * 2 * math.Pi)
}

func stepsToRadians(s uint16, gearRatio float64) float64 {
	return (float64(s) * 2 / (gearRatio * 200)) * (2 * math.Pi)
}

func radiansToSteps(rads, gearRatio float64) uint16 {
	return uint16(((rads / (2 * math.Pi)) * gearRatio * 200) / 2) // divide by 2 because tmc2209 produces 2 index pulses per microstep
}

func degreesToRadians(d float64) float64 {
	return d * (math.Pi / 180)
}
