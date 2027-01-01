# Cluster RBAC (Principle of Least Privilege)

Defines granular ServiceAccounts, namespace-scoped Roles, read-only ClusterRoles, and explicit bindings to eliminate wildcard permissions and privilege escalation paths.

## RBAC Permission Matrix

| ServiceAccount | Scope | Role / ClusterRole | Permitted Resources & Verbs | Denied High-Risk Access |
| :--- | :--- | :--- | :--- | :--- |
| `my-app-sa` | `hardened-app` | `Role/my-app-config-reader` | `get` on `configmaps/my-app-config` only | All secrets, pods, exec, writes |
| `backend-sa` | `hardened-app` | `Role/backend-secret-reader` | `get` on `secrets/backend-runtime-secret` only | Listing/watching secrets, writes |
| `ci-deployer-sa` | `hardened-app` | `Role/ci-deployer-role` | Manage `deployments`, `replicasets`, `services`, `configmaps`, `poddisruptionbudgets` | Secrets, `pods/exec`, RBAC changes, cluster-wide resources |
| `security-auditor-sa` | Cluster | `ClusterRole/cluster-security-auditor` | `get/list/watch` on namespaces, pods, deployments, networkpolicies, and RBAC objects | All `secrets`, `pods/exec`, all mutating verbs |

## Security Controls

- All ServiceAccounts explicitly disable `automountServiceAccountToken: false`.
- Zero wildcard (`*`) entries across `apiGroups`, `resources`, or `verbs`.
- Zero `cluster-admin` bindings and zero escalation verbs (`escalate`, `bind`, `impersonate`).
- Secret access is strictly namespace-scoped, read-only (`get`), and pinned by `resourceNames`.

## Usage & Verification

```bash
# Static least-privilege RBAC audit
./k8s/rbac/verify-rbac.sh

# Apply RBAC manifests
kubectl apply -k k8s/rbac/

# Verify permissions with kubectl auth can-i
kubectl auth can-i get configmaps/my-app-config -n hardened-app --as=system:serviceaccount:hardened-app:my-app-sa
# Expected: yes

kubectl auth can-i list secrets -n hardened-app --as=system:serviceaccount:hardened-app:my-app-sa
# Expected: no

kubectl auth can-i get secrets --all-namespaces --as=system:serviceaccount:hardened-app:security-auditor-sa
# Expected: no

kubectl auth can-i list networkpolicies --all-namespaces --as=system:serviceaccount:hardened-app:security-auditor-sa
# Expected: yes
```
