package main

import (
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"testing"
	"time"
)

func TestEnforceNonRoot(t *testing.T) {
	if err := enforceNonRoot(0); err == nil {
		t.Fatal("expected error when running as UID 0")
	}
	if err := enforceNonRoot(65532); err != nil {
		t.Fatalf("expected non-root UID 65532 to be allowed, got: %v", err)
	}
}

func TestInternalData(t *testing.T) {
	srv := NewServer()
	srv.getUID = func() int { return 65532 }
	srv.getGID = func() int { return 65532 }
	srv.now = func() time.Time { return time.Date(2027, 1, 1, 0, 0, 0, 0, time.UTC) }

	req := httptest.NewRequest(http.MethodGet, "/internal/data", nil)
	rec := httptest.NewRecorder()
	srv.Routes().ServeHTTP(rec, req)

	if rec.Code != http.StatusOK {
		t.Fatalf("expected status 200, got %d", rec.Code)
	}

	var resp DataResponse
	if err := json.NewDecoder(rec.Body).Decode(&resp); err != nil {
		t.Fatalf("failed to decode JSON: %v", err)
	}
	if resp.Service != "backend" || !resp.Isolated || resp.UID != 65532 || resp.GID != 65532 {
		t.Fatalf("unexpected data response: %+v", resp)
	}
	if resp.Timestamp != "2027-01-01T00:00:00Z" {
		t.Fatalf("unexpected timestamp: %s", resp.Timestamp)
	}
}

func TestHealthzAndReadyz(t *testing.T) {
	srv := NewServer()
	srv.getUID = func() int { return 65532 }
	srv.getGID = func() int { return 65532 }

	for _, path := range []string{"/healthz", "/readyz"} {
		req := httptest.NewRequest(http.MethodGet, path, nil)
		rec := httptest.NewRecorder()
		srv.Routes().ServeHTTP(rec, req)
		if rec.Code != http.StatusOK {
			t.Fatalf("%s expected status 200, got %d", path, rec.Code)
		}
	}
}
