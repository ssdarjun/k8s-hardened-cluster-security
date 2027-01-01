# Non-Root Containers

This directory demonstrates hardened, multi-stage container builds configured to run workloads exclusively under unprivileged user contexts.

## Services

| Service | Port | Base Runtime | UID:GID | Purpose |
| :--- | :--- | :--- | :--- | :--- |
| `my-app` | `8080` | `gcr.io/distroless/static-debian12:nonroot` | `65532:65532` | Public-facing API service proxying requests to `backend` |
| `backend` | `8081` | `gcr.io/distroless/static-debian12:nonroot` | `65532:65532` | Isolated internal data service |

## Security Design Patterns

1. **Multi-Stage Builds:** Go toolchain and build artifacts stay exclusively in the `builder` stage (`golang:1.24-alpine`). Only the statically compiled, symbol-stripped binary (`CGO_ENABLED=0`, `-trimpath`, `-ldflags="-s -w"`) is copied into the final image.
2. **Distroless Minimal Runtime:** Final images use `gcr.io/distroless/static-debian12:nonroot`, eliminating shells (`/bin/sh`), package managers (`apt`/`apk`), and unnecessary OS utilities to minimize attack surface and CVE exposure.
3. **Explicit Non-Root Execution:**
   - Both Dockerfiles set `USER 65532:65532` and `COPY --chown=65532:65532`.
   - Both Go binaries include a startup guard (`enforceNonRoot`) that refuses to run if `os.Geteuid() == 0`.
4. **Unprivileged Ports & Read-Only Compatibility:** Services bind to unprivileged ports (`8080`, `8081`) and require zero filesystem writes, making them directly compatible with Kubernetes `readOnlyRootFilesystem: true`.
5. **HTTP Hardening:** Servers configure explicit timeouts (`ReadHeaderTimeout`, `ReadTimeout`, `WriteTimeout`, `IdleTimeout`), security response headers (`X-Content-Type-Options`, `X-Frame-Options`, `Cache-Control`), and graceful shutdown on `SIGINT`/`SIGTERM`.

## Build & Test

```bash
# Run unit tests
(cd services/my-app && go test -v ./...)
(cd services/backend && go test -v ./...)

# Build container images
docker build -t my-app:latest services/my-app
docker build -t backend:latest services/backend

# Verify non-root configuration
./services/verify-non-root.sh
```
