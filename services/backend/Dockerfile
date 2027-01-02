# syntax=docker/dockerfile:1.7

# Stage 1: Build static Go binary in an isolated builder image
FROM golang:1.24-alpine AS builder

WORKDIR /src

COPY go.mod ./
RUN go mod download

COPY main.go ./

# Build a static, reproducible, symbol-stripped binary with no CGO dependencies
RUN CGO_ENABLED=0 GOOS=linux GOARCH=amd64 \
    go build -trimpath -ldflags="-s -w" -o /out/backend .

# Stage 2: Minimal distroless non-root runtime image (no shell, no package manager, UID 65532)
FROM gcr.io/distroless/static-debian12:nonroot

LABEL org.opencontainers.image.title="backend" \
      org.opencontainers.image.description="Hardened non-root internal backend microservice" \
      org.opencontainers.image.source="https://github.com/ssdarjun/k8s-hardened-cluster-security"

WORKDIR /app

COPY --from=builder --chown=65532:65532 /out/backend /app/backend

# Run exclusively as unprivileged user (nonroot:nonroot = 65532:65532)
USER 65532:65532

# Non-privileged application port (> 1024)
EXPOSE 8081

ENTRYPOINT ["/app/backend"]
