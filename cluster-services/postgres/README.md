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

## Creating app role credentials

Each managed role in `cluster.yaml` expects a `kubernetes.io/basic-auth` secret in the `postgres` namespace:

```bash
kubectl create secret generic <app>-db-credentials \
  -n postgres \
  --type=kubernetes.io/basic-auth \
  --from-literal=username=<app> \
  --from-literal=password="$(openssl rand -base64 24)"
```
