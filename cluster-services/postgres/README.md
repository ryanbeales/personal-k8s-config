# Shared PostgreSQL (CloudNativePG)

Single-instance PostgreSQL 19 cluster pinned to `crobasaurusrex` on ZFS (`/stash/postgres/main`), with `pgvector` and `vchord` extensions loaded via Kubernetes ImageVolumes.

Service endpoint for in-cluster apps:
- Read/Write: `postgres-rw.postgres.svc.cluster.local:5432`

## One-time host directory setup on `crobasaurusrex`

```bash
sudo mkdir -p /stash/postgres/main
sudo chown 26:26 /stash/postgres/main
sudo chmod 700 /stash/postgres/main
```

## Creating app role credentials (run on `crobasaurusrex`)

Each managed role in `cluster.yaml` expects a `kubernetes.io/basic-auth` secret in the `postgres` namespace. Use `openssl rand -hex 24` so the password has no URL-unsafe characters for `DATABASE_URL` connection strings:

```bash
APP="<app>"
PW=$(openssl rand -hex 24)

sudo k3s kubectl create secret generic "${APP}-db-credentials" \
  -n postgres \
  --type=kubernetes.io/basic-auth \
  --from-literal=username="${APP}" \
  --from-literal=password="${PW}"

# Optional: also create a connection URL secret in the app's namespace
sudo k3s kubectl create secret generic "${APP}-db-credentials" \
  -n "${APP}" \
  --from-literal=database-url="postgres://${APP}:${PW}@postgres-rw.postgres.svc.cluster.local:5432/${APP}?sslmode=require"
```

If you create a new role secret *after* the `postgres-1` pod is already running, restart the pod (`kubectl delete pod -n postgres postgres-1`) so CNPG's role reconciler picks it up immediately.
