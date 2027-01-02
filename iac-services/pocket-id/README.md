# Pocket ID IaC (Crossplane + `pocket-id/pocketid`)

Manages Pocket ID OIDC clients and groups declaratively via Crossplane's Terraform provider (`tf.upbound.io/v1beta1`), talking directly to Pocket ID in-cluster (`http://pocket-id.pocket-id.svc.cluster.local:1411`).

## One-Time Setup: Create Pocket ID API Key Secret

1. In Pocket ID, go to **Settings → Account → API Keys** (`https://id.crobasaurusrex.ryanbeales.com/settings/account/api-keys`) and create an API key (e.g. `crossplane`) with scopes:
   - `clients:read`, `clients:write`
   - `groups:read`, `groups:write`
   - `users:read`
2. Store the key in `crossplane-system/pocket-id-creds`:

```bash
kubectl create secret generic pocket-id-creds \
  -n crossplane-system \
  --from-literal=api-token='<your-pocket-id-api-key>' \
  --dry-run=client -o yaml | kubectl apply -f -
```

## Reading Generated Client Credentials

Crossplane writes all Terraform outputs into the `crossplane-system/pocket-id-clients` Secret. For example, to read Memos's generated client ID and secret:

```bash
kubectl get secret pocket-id-clients -n crossplane-system \
  -o jsonpath='client_id={.data.memos_client_id}{"\n"}client_secret={.data.memos_client_secret}{"\n"}'
```

Decode a specific key:

```bash
kubectl get secret pocket-id-clients -n crossplane-system -o jsonpath='{.data.memos_client_secret}' | base64 -d; echo
```
