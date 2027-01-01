# Container Vulnerability & Misconfiguration Scanning (Trivy)

Integrates [Aqua Trivy](https://trivy.dev/) for local developer scanning and automated GitHub Actions CI enforcement against `HIGH` and `CRITICAL` vulnerabilities, exposed secrets, and Kubernetes/Dockerfile misconfigurations.

## Files

- `security/trivy/trivy.yaml` — Standardized Trivy configuration enforcing `HIGH,CRITICAL` severity gates, `exit-code: 1`, secret/misconfig scanners, and `ignore-unfixed: true`.
- `security/trivy/.trivyignore` — Audited exception policy template requiring ticket references and expiration dates.
- `scripts/scan-images.sh` — Local scanning wrapper supporting image vulnerability scanning, IaC misconfiguration checks (`--config`), and CycloneDX SBOM generation (`--sbom`).
- `.github/workflows/security-scan.yml` — Automated GitHub Actions workflow running Trivy image scans, IaC scans, SARIF uploads to GitHub Code Scanning, and repository security verification scripts on push, PR, and weekly schedule.

## Local Usage

```bash
# Scan my-app:latest directly with Trivy
trivy image --severity HIGH,CRITICAL my-app:latest

# Or run the standardized local scan wrapper
./scripts/scan-images.sh my-app:latest

# Scan both images, Kubernetes manifests, and generate CycloneDX SBOMs
./scripts/scan-images.sh --config --sbom my-app:latest backend:latest
```
