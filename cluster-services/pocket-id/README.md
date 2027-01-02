# Pocket ID

Lightweight, passkey-first OpenID Connect (OIDC) identity provider backed by the shared CNPG PostgreSQL 19 cluster (`FILE_BACKEND=database`, fully stateless).

- **URL:** `https://id.crobasaurusrex.ryanbeales.com`
- **Initial Admin Setup:** `https://id.crobasaurusrex.ryanbeales.com/signup/setup`

## Required Secrets (one-time setup)

Create the CNPG database role credentials and Pocket ID app secrets:

```bash
PW=$(openssl rand -hex 24)
ENC_KEY=$(openssl rand -base64 32)

# 1. CNPG managed role credentials (in postgres namespace)
kubectl create secret generic pocketid-db-credentials \
  -n postgres \
  --type=kubernetes.io/basic-auth \
  --from-literal=username=pocketid \
  --from-literal=password="${PW}"

# 2. Database connection string (in pocket-id namespace)
kubectl create secret generic pocket-id-db-credentials \
  -n pocket-id \
  --from-literal=database-url="postgres://pocketid:${PW}@postgres-rw.postgres.svc.cluster.local:5432/pocketid?sslmode=require"

# 3. Encryption key (in pocket-id namespace)
kubectl create secret generic pocket-id-secrets \
  -n pocket-id \
  --from-literal=encryption-key="${ENC_KEY}"
```

If `postgres-1` was already running before creating `pocketid-db-credentials`, restart it (`kubectl delete pod -n postgres postgres-1`) so CNPG reconciles the `pocketid` role immediately.
