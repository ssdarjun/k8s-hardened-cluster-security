#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TRIVY_CONFIG="${REPO_ROOT}/security/trivy/trivy.yaml"
SEVERITY="${TRIVY_SEVERITY:-HIGH,CRITICAL}"
EXIT_CODE="${TRIVY_EXIT_CODE:-1}"
DRY_RUN=false
SCAN_CONFIG=false
GENERATE_SBOM=false
IMAGES=()

usage() {
  cat <<EOF
Usage: $(basename "$0") [OPTIONS] [IMAGE...]

Scans container images and Kubernetes/Dockerfile configurations with Trivy.
Defaults to scanning: my-app:latest

Options:
  --severity LIST   Comma-separated severity filter (default: HIGH,CRITICAL)
  --config          Also run Trivy IaC/misconfiguration scan across the repository
  --sbom            Generate CycloneDX SBOM JSON files in ./sbom/
  --dry-run         Print Trivy commands without executing them
  -h, --help        Show this help message

Examples:
  $(basename "$0") my-app:latest
  $(basename "$0") --config my-app:latest backend:latest
  $(basename "$0") --sbom my-app:latest
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --severity)
      SEVERITY="$2"
      shift 2
      ;;
    --config)
      SCAN_CONFIG=true
      shift
      ;;
    --sbom)
      GENERATE_SBOM=true
      shift
      ;;
    --dry-run)
      DRY_RUN=true
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    -*)
      echo "Unknown option: $1" >&2
      usage >&2
      exit 2
      ;;
    *)
      IMAGES+=("$1")
      shift
      ;;
  esac
done

if [[ ${#IMAGES[@]} -eq 0 ]]; then
  IMAGES=("my-app:latest")
fi

run_cmd() {
  if [[ "${DRY_RUN}" == "true" ]]; then
    echo "[dry-run] $*"
  else
    "$@"
  fi
}

if [[ "${DRY_RUN}" != "true" ]] && ! command -v trivy >/dev/null 2>&1; then
  echo "Error: 'trivy' is not installed. Install from https://trivy.dev/latest/getting-started/installation/" >&2
  exit 127
fi

for img in "${IMAGES[@]}"; do
  echo "=== Scanning image: ${img} (severity: ${SEVERITY}) ==="
  run_cmd trivy image \
    --config "${TRIVY_CONFIG}" \
    --severity "${SEVERITY}" \
    --exit-code "${EXIT_CODE}" \
    "${img}"

  if [[ "${GENERATE_SBOM}" == "true" ]]; then
    sbom_dir="${REPO_ROOT}/sbom"
    safe_name="${img//[:\/]/_}"
    run_cmd mkdir -p "${sbom_dir}"
    echo "=== Generating CycloneDX SBOM for ${img} ==="
    run_cmd trivy image \
      --format cyclonedx \
      --output "${sbom_dir}/${safe_name}.cdx.json" \
      "${img}"
  fi
done

if [[ "${SCAN_CONFIG}" == "true" ]]; then
  echo "=== Scanning Kubernetes manifests & Dockerfiles for misconfigurations ==="
  run_cmd trivy config \
    --config "${TRIVY_CONFIG}" \
    --severity "${SEVERITY}" \
    --exit-code "${EXIT_CODE}" \
    "${REPO_ROOT}"
fi

echo "Trivy security scan completed successfully."
