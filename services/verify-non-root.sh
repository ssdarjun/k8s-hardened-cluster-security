#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
FAILED=0

echo "=== Verifying Non-Root Multi-Stage Dockerfiles ==="

for dockerfile in "${SCRIPT_DIR}"/*/Dockerfile; do
  svc_name="$(basename "$(dirname "${dockerfile}")")"
  echo "Checking ${svc_name} (${dockerfile})..."

  # 1. Must be multi-stage (at least 2 FROM instructions)
  from_count="$(grep -ciE '^[[:space:]]*FROM[[:space:]]+' "${dockerfile}")"
  if [[ "${from_count}" -lt 2 ]]; then
    echo "  [FAIL] ${svc_name}: expected multi-stage Dockerfile (>= 2 FROM statements), found ${from_count}"
    FAILED=1
  else
    echo "  [PASS] Multi-stage build (${from_count} stages)"
  fi

  # 2. Must specify a non-root USER instruction in the final stage
  last_user="$(grep -iE '^[[:space:]]*USER[[:space:]]+' "${dockerfile}" | tail -n 1 | awk '{print $2}' || true)"
  if [[ -z "${last_user}" ]]; then
    echo "  [FAIL] ${svc_name}: missing USER directive"
    FAILED=1
  elif [[ "${last_user}" == "root" || "${last_user}" == "0" || "${last_user}" == 0:* ]]; then
    echo "  [FAIL] ${svc_name}: USER directive runs as root (${last_user})"
    FAILED=1
  else
    echo "  [PASS] Non-root USER configured (${last_user})"
  fi

  # 3. Must expose only non-privileged ports (> 1024)
  while IFS= read -r port; do
    port_num="${port%%/*}"
    if [[ "${port_num}" -le 1024 ]]; then
      echo "  [FAIL] ${svc_name}: exposes privileged port ${port}"
      FAILED=1
    else
      echo "  [PASS] Exposes unprivileged port ${port}"
    fi
  done < <(grep -iE '^[[:space:]]*EXPOSE[[:space:]]+' "${dockerfile}" | awk '{for(i=2;i<=NF;i++) print $i}')

  # 4. If Docker daemon is accessible and image exists locally, verify image config User
  if command -v docker >/dev/null 2>&1 && docker image inspect "${svc_name}:latest" >/dev/null 2>&1; then
    img_user="$(docker image inspect --format '{{.Config.User}}' "${svc_name}:latest")"
    if [[ -z "${img_user}" || "${img_user}" == "root" || "${img_user}" == "0" || "${img_user}" == 0:* ]]; then
      echo "  [FAIL] ${svc_name}:latest image Config.User is root/empty (${img_user:-<empty>})"
      FAILED=1
    else
      echo "  [PASS] Image ${svc_name}:latest Config.User=${img_user}"
    fi
  fi
done

if [[ "${FAILED}" -ne 0 ]]; then
  echo "Non-root verification FAILED."
  exit 1
fi

echo "All non-root container checks PASSED."
