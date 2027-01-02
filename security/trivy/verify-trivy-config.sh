#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"

echo "=== Verifying Trivy Configuration & Security Workflow ==="

ruby -ryaml -e '
root = ARGV[0]
errors = []

trivy_cfg = YAML.load_file(File.join(root, "security/trivy/trivy.yaml"))
severities = trivy_cfg["severity"] || []
errors << "trivy.yaml must include HIGH severity" unless severities.include?("HIGH")
errors << "trivy.yaml must include CRITICAL severity" unless severities.include?("CRITICAL")
errors << "trivy.yaml must enforce exit-code: 1" unless trivy_cfg["exit-code"] == 1
puts "  [PASS] security/trivy/trivy.yaml enforces HIGH/CRITICAL with exit-code=1" if errors.empty?

wf = YAML.load_file(File.join(root, ".github/workflows/security-scan.yml"))
perms = wf["permissions"] || {}
errors << "security-scan.yml must set minimal top-level permissions (contents: read)" unless perms == { "contents" => "read" }
jobs = wf["jobs"] || {}
errors << "security-scan.yml missing trivy-config-scan job" unless jobs.key?("trivy-config-scan")
errors << "security-scan.yml missing trivy-image-scan job" unless jobs.key?("trivy-image-scan")
puts "  [PASS] .github/workflows/security-scan.yml defines hardened Trivy CI jobs" if errors.empty?

unless errors.empty?
  warn "Trivy verification FAILED:"
  errors.each { |e| warn "  - #{e}" }
  exit 1
end
' "${REPO_ROOT}"

bash -n "${REPO_ROOT}/scripts/scan-images.sh"
"${REPO_ROOT}/scripts/scan-images.sh" --dry-run --config --sbom my-app:latest

echo "All Trivy configuration and script checks PASSED."
