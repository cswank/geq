package server

import (
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"github.com/cswank/geq/controller/internal/mount"
)

// The pages show the response body when the mount refuses something.
func TestRefusalReason(t *testing.T) {
	m, err := mount.New("", 40, -105, 23, 24)
	if err != nil {
		t.Fatal(err)
	}
	srv, err := New(m)
	if err != nil {
		t.Fatal(err)
	}

	req := httptest.NewRequest("POST", "/ra", strings.NewReader(`{"hz": 0.1}`))
	w := httptest.NewRecorder()
	srv.mux.ServeHTTP(w, req)
	if w.Code != http.StatusInternalServerError || strings.TrimSpace(w.Body.String()) != "no ra motor" {
		t.Errorf("got %d %q", w.Code, w.Body)
	}
}
