package main

import (
	"database/sql"
	"fmt"
	"log"
	"strconv"
	"strings"

	_ "modernc.org/sqlite"
)

type object struct {
	id     string
	ra     string
	dec    string
	raDeg  float64
	decDeg float64
}

func main() {
	db, err := sql.Open("sqlite", "file:../../controller/internal/server/files/objects.db")
	if err != nil {
		log.Fatal(err)
	}

	rows, err := db.Query("SELECT id, ra, dec from objects")
	if err != nil {
		log.Fatal(err)
	}

	var objs []object
	for rows.Next() {
		var o object
		if err := rows.Scan(&o.id, &o.ra, &o.dec); err != nil {
			log.Fatal(err)
		}
		objs = append(objs, o)
	}

	for _, o := range objs {
		fmt.Println(o.id)
		ra, dec, err := coords(o.ra, o.dec)
		if err != nil {
			log.Fatal(err)
		}
		if _, err := db.Exec("UPDATE objects SET ra_degrees = ?, dec_degrees = ? WHERE id = ?", ra, dec, o.id); err != nil {
			log.Fatal(err)
		}
	}
}

func coords(ra, dec string) (float64, float64, error) {
	degrees, minutes, seconds, err := hms(dec)
	if err != nil {
		return 0, 0, err
	}

	dd := degrees + (minutes / 60) + (seconds / 3600)

	hours, minutes, seconds, err := hms(ra)
	if err != nil {
		return 0, 0, err
	}

	rd := (15 * hours) + (15 * (minutes / 60)) + (15 * (seconds / 3600))

	return rd, dd, nil
}

func hms(s string) (float64, float64, float64, error) {
	ss, err := splitCoord(s)
	if err != nil {
		return 0, 0, 0, err
	}
	f, err := parseFloats(ss[0], ss[1], ss[2])
	if err != nil {
		return 0, 0, 0, err
	}

	return f[0], f[1], f[2], nil
}

func splitCoord(s string) ([]string, error) {
	s = strings.TrimSpace(s)
	matches := strings.Split(s, ":")
	if len(matches) < 2 {
		return nil, fmt.Errorf("Cannot parse 'HDM' string: %s", s)
	}

	for i, m := range matches {
		matches[i] = strings.TrimSpace(m)
	}

	return matches, nil
}

func parseFloats(in ...string) ([]float64, error) {
	out := make([]float64, len(in))
	for i, s := range in {
		d, err := strconv.ParseFloat(s, 64)
		if err != nil {
			return nil, err
		}
		out[i] = d
	}

	return out, nil
}
