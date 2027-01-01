package main

import (
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"testing"
)

func TestEnforceNonRoot(t *testing.T) {
	if err := enforceNonRoot(0); err == nil {
		t.Fatal("expected error when running as UID 0")
	}
	if err := enforceNonRoot(65532); err != nil {
		t.Fatalf("expected non-root UID 65532 to be allowed, got: %v", err)
	}
}

func TestHealthzAndSecurityHeaders(t *testing.T) {
	srv := NewServer("http://127.0.0.1:0")
	srv.getUID = func() int { return 65532 }
	srv.getGID = func() int { return 65532 }

	req := httptest.NewRequest(http.MethodGet, "/healthz", nil)
	rec := httptest.NewRecorder()
	srv.Routes().ServeHTTP(rec, req)

	if rec.Code != http.StatusOK {
		t.Fatalf("expected status 200, got %d", rec.Code)
	}
	if got := rec.Header().Get("X-Content-Type-Options"); got != "nosniff" {
		t.Fatalf("expected nosniff header, got %q", got)
	}
	if got := rec.Header().Get("X-Frame-Options"); got != "DENY" {
		t.Fatalf("expected DENY frame header, got %q", got)
	}

	var resp HealthResponse
	if err := json.NewDecoder(rec.Body).Decode(&resp); err != nil {
		t.Fatalf("failed to decode JSON: %v", err)
	}
	if !resp.NonRoot || resp.UID != 65532 || resp.GID != 65532 || resp.Service != "my-app" {
		t.Fatalf("unexpected health response: %+v", resp)
	}
}

func TestReadyz(t *testing.T) {
	srv := NewServer("http://127.0.0.1:0")
	req := httptest.NewRequest(http.MethodGet, "/readyz", nil)
	rec := httptest.NewRecorder()
	srv.Routes().ServeHTTP(rec, req)

	if rec.Code != http.StatusOK {
		t.Fatalf("expected status 200, got %d", rec.Code)
	}
}

func TestDataProxySuccess(t *testing.T) {
	backend := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.URL.Path != "/internal/data" {
			t.Errorf("unexpected path %s", r.URL.Path)
		}
		w.Header().Set("Content-Type", "application/json")
		_, _ = w.Write([]byte(`{"service":"backend","isolated":true}`))
	}))
	defer backend.Close()

	srv := NewServer(backend.URL)
	srv.getUID = func() int { return 65532 }

	req := httptest.NewRequest(http.MethodGet, "/api/data", nil)
	rec := httptest.NewRecorder()
	srv.Routes().ServeHTTP(rec, req)

	if rec.Code != http.StatusOK {
		t.Fatalf("expected status 200, got %d", rec.Code)
	}

	var resp ProxyResponse
	if err := json.NewDecoder(rec.Body).Decode(&resp); err != nil {
		t.Fatalf("failed to decode proxy response: %v", err)
	}
	if resp.Service != "my-app" || resp.UID != 65532 {
		t.Fatalf("unexpected proxy response: %+v", resp)
	}
}
