# Network Policies (Zero-Trust Namespace Isolation)

Implements strict zero-trust network segmentation for the `hardened-app` namespace using a default-deny baseline and explicit least-privilege allow rules.

## Traffic Matrix

| Source | Destination | Port / Protocol | Policy | Action |
| :--- | :--- | :--- | :--- | :--- |
| Any pod | Any pod / external | Any | `default-deny-all` | **DENY** |
| `hardened-app/*` | `kube-system` (`k8s-app=kube-dns`) | `53/UDP`, `53/TCP` | `allow-dns-egress` | **ALLOW** |
| `ingress-nginx` controller | `hardened-app` (`app=my-app`) | `8080/TCP` | `allow-ingress-to-my-app` | **ALLOW** |
| `hardened-app` (`app=my-app`) | `hardened-app` (`app=backend`) | `8081/TCP` | `allow-my-app-egress-to-backend` + `allow-backend-ingress-from-my-app` | **ALLOW** |
| `hardened-app` (`app=backend`) | Any non-DNS destination | Any | `default-deny-all` | **DENY** |
| Other namespaces | `hardened-app` (`app=backend`) | Any | `default-deny-all` | **DENY** |

## Manifests

- `00-default-deny-all.yaml` — Namespace-wide default-deny policy covering both `Ingress` and `Egress`.
- `01-allow-dns-egress.yaml` — Scopes DNS resolution exclusively to `kube-dns` in `kube-system`.
- `02-allow-ingress-to-my-app.yaml` — Permits north-south traffic only from `ingress-nginx` to `my-app:8080`.
- `03-allow-my-app-to-backend.yaml` — Bidirectional east-west isolation permitting `my-app` → `backend:8081`.
- `examples/allow-restricted-external-https.yaml` — Optional egress template blocking RFC1918 networks and cloud metadata (`169.254.169.254/32`).

## Usage & Verification

> Note: Enforcement requires a NetworkPolicy-capable CNI plugin (e.g., Cilium, Calico, or Antrea).

```bash
# Static validation of NetworkPolicy manifests
./k8s/network-policies/verify-network-policies.sh

# Apply all active Network Policies
kubectl apply -k k8s/network-policies/

# Inspect active policies in hardened-app
kubectl get networkpolicies -n hardened-app
```
