# Pod Security Admission (Restricted Standard)

Enforces the Kubernetes `restricted` Pod Security Standard at both the namespace and cluster control-plane level to prevent privilege escalation and container breakouts.

## Manifests

- `namespace.yaml` — Creates the `hardened-app` namespace with `enforce`, `audit`, and `warn` set to `restricted`.
- `admission-configuration.yaml` — Control-plane `AdmissionConfiguration` for `kube-apiserver` setting `restricted` as the cluster-wide default while exempting only `kube-system`.
- `deployments.yaml` — Hardened Deployments for `my-app` and `backend` complying with every `restricted` requirement:
  - `runAsNonRoot: true`, `runAsUser: 65532`, `runAsGroup: 65532`, `fsGroup: 65532`
  - `seccompProfile.type: RuntimeDefault`
  - `allowPrivilegeEscalation: false`
  - `readOnlyRootFilesystem: true` (with size-bounded `emptyDir` mounted at `/tmp`)
  - `capabilities.drop: ["ALL"]`
  - `automountServiceAccountToken: false`
  - `hostNetwork: false`, `hostPID: false`, `hostIPC: false`
- `services.yaml` — ClusterIP Services for `my-app` (`8080`) and `backend` (`8081`).
- `pdb.yaml` — PodDisruptionBudgets maintaining high availability during maintenance.
- `examples/insecure-pod-rejected.yaml` — Negative test pod that PSA rejects on admission.

## Usage & Verification

```bash
# Static validation of manifests
./k8s/pod-security-admission/verify-psa.sh

# Apply hardened namespace and workloads
kubectl apply -k k8s/pod-security-admission/

# Verify that non-compliant pods are rejected by Pod Security Admission
kubectl apply -f k8s/pod-security-admission/examples/insecure-pod-rejected.yaml
# Expected: Error from server (Forbidden): pods "insecure-test-pod" is forbidden:
# violates PodSecurity "restricted:latest"
```
