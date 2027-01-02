package main

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"log"
	"net/http"
	"os"
	"os/signal"
	"syscall"
	"time"
)

const (
	defaultPort       = "8080"
	defaultBackendURL = "http://backend.hardened-app.svc.cluster.local:8081"
	serviceName       = "my-app"
)

type Server struct {
	backendURL string
	httpClient *http.Client
	getUID     func() int
	getGID     func() int
}

type HealthResponse struct {
	Status  string `json:"status"`
	Service string `json:"service"`
	UID     int    `json:"uid"`
	GID     int    `json:"gid"`
	NonRoot bool   `json:"non_root"`
}

type ProxyResponse struct {
	Service string          `json:"service"`
	UID     int             `json:"uid"`
	Backend json.RawMessage `json:"backend"`
}

func NewServer(backendURL string) *Server {
	return &Server{
		backendURL: backendURL,
		httpClient: &http.Client{
			Timeout: 3 * time.Second,
		},
		getUID: os.Geteuid,
		getGID: os.Getegid,
	}
}

func (s *Server) Routes() http.Handler {
	mux := http.NewServeMux()
	mux.HandleFunc("GET /", s.handleIndex)
	mux.HandleFunc("GET /healthz", s.handleHealthz)
	mux.HandleFunc("GET /readyz", s.handleReadyz)
	mux.HandleFunc("GET /api/data", s.handleData)
	return withSecurityHeaders(mux)
}

func withSecurityHeaders(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("X-Content-Type-Options", "nosniff")
		w.Header().Set("X-Frame-Options", "DENY")
		w.Header().Set("Cache-Control", "no-store")
		next.ServeHTTP(w, r)
	})
}

func writeJSON(w http.ResponseWriter, status int, payload any) {
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(status)
	if err := json.NewEncoder(w).Encode(payload); err != nil {
		log.Printf("error encoding JSON response: %v", err)
	}
}

func (s *Server) handleIndex(w http.ResponseWriter, _ *http.Request) {
	uid := s.getUID()
	gid := s.getGID()
	writeJSON(w, http.StatusOK, HealthResponse{
		Status:  "running",
		Service: serviceName,
		UID:     uid,
		GID:     gid,
		NonRoot: uid != 0,
	})
}

func (s *Server) handleHealthz(w http.ResponseWriter, _ *http.Request) {
	uid := s.getUID()
	gid := s.getGID()
	writeJSON(w, http.StatusOK, HealthResponse{
		Status:  "ok",
		Service: serviceName,
		UID:     uid,
		GID:     gid,
		NonRoot: uid != 0,
	})
}

func (s *Server) handleReadyz(w http.ResponseWriter, _ *http.Request) {
	writeJSON(w, http.StatusOK, map[string]string{
		"status":  "ready",
		"service": serviceName,
	})
}

func (s *Server) handleData(w http.ResponseWriter, r *http.Request) {
	req, err := http.NewRequestWithContext(r.Context(), http.MethodGet, s.backendURL+"/internal/data", nil)
	if err != nil {
		writeJSON(w, http.StatusInternalServerError, map[string]string{"error": "failed to create backend request"})
		return
	}

	resp, err := s.httpClient.Do(req)
	if err != nil {
		writeJSON(w, http.StatusBadGateway, map[string]string{"error": "backend unreachable"})
		return
	}
	defer resp.Body.Close()

	body, err := io.ReadAll(io.LimitReader(resp.Body, 1<<20))
	if err != nil {
		writeJSON(w, http.StatusBadGateway, map[string]string{"error": "failed to read backend response"})
		return
	}

	if resp.StatusCode != http.StatusOK {
		writeJSON(w, http.StatusBadGateway, map[string]string{"error": fmt.Sprintf("backend returned status %d", resp.StatusCode)})
		return
	}

	if !json.Valid(body) {
		writeJSON(w, http.StatusBadGateway, map[string]string{"error": "invalid backend JSON payload"})
		return
	}

	writeJSON(w, http.StatusOK, ProxyResponse{
		Service: serviceName,
		UID:     s.getUID(),
		Backend: json.RawMessage(body),
	})
}

func enforceNonRoot(uid int) error {
	if uid == 0 {
		return errors.New("refusing to start as root (UID 0); run container under an unprivileged user")
	}
	return nil
}

func envOrDefault(key, fallback string) string {
	if value := os.Getenv(key); value != "" {
		return value
	}
	return fallback
}

func main() {
	if err := enforceNonRoot(os.Geteuid()); err != nil {
		log.Fatal(err)
	}

	port := envOrDefault("PORT", defaultPort)
	backendURL := envOrDefault("BACKEND_URL", defaultBackendURL)

	srv := NewServer(backendURL)
	httpServer := &http.Server{
		Addr:              ":" + port,
		Handler:           srv.Routes(),
		ReadHeaderTimeout: 5 * time.Second,
		ReadTimeout:       10 * time.Second,
		WriteTimeout:      15 * time.Second,
		IdleTimeout:       60 * time.Second,
	}

	ctx, stop := signal.NotifyContext(context.Background(), syscall.SIGINT, syscall.SIGTERM)
	defer stop()

	go func() {
		log.Printf("%s listening on :%s (uid=%d, gid=%d)", serviceName, port, os.Geteuid(), os.Getegid())
		if err := httpServer.ListenAndServe(); err != nil && !errors.Is(err, http.ErrServerClosed) {
			log.Fatalf("server error: %v", err)
		}
	}()

	<-ctx.Done()
	log.Println("shutting down gracefully...")

	shutdownCtx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()
	if err := httpServer.Shutdown(shutdownCtx); err != nil {
		log.Printf("graceful shutdown failed: %v", err)
	}
}
