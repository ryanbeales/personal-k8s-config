# System Upgrade Controller

Automated, GitOps-managed K3s binary upgrades across all cluster nodes using Rancher's [system-upgrade-controller](https://github.com/rancher/system-upgrade-controller).

## How It Works

- `kustomization.yaml` installs the upstream `system-upgrade-controller` CRD and controller manifests into the `system-upgrade` namespace.
- `server-plan.yaml` upgrades control-plane nodes (`node-role.kubernetes.io/control-plane=true`, i.e., `crobasaurusrex`) one at a time.
- `agent-plan.yaml` waits for `server-plan` to complete (via `prepare: [prepare, server-plan]`), then upgrades all worker nodes (`crobceratops`, `croblodocus`, and `crobputer`) one at a time.
- Both plans use `cordon: true` without `drain` so new pods are paused during the brief binary swap/restart without forcibly evicting local-storage, NFS, or GPU-pinned workloads.
- Versions are pinned in `server-plan.yaml` and `agent-plan.yaml` and tracked by Renovate (`.github/renovate.json5`), which opens a PR when new `k3s-io/k3s` releases are published (separate PRs for patch vs. minor upgrades, never auto-merged).

## Checking Upgrade Status

```powershell
kubectl get plans -n system-upgrade
kubectl get jobs,pods -n system-upgrade
kubectl get nodes -o wide
```
