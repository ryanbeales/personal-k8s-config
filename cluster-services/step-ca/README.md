# Smallstep `step-ca`

Private X.509 and SSH Certificate Authority deployed with `DOCKER_STEPCA_INIT_SSH=true` and `DOCKER_STEPCA_INIT_REMOTE_MANAGEMENT=true`.

- **LAN URL:** `https://step-ca.crobasaurusrex.ryanbeales.com:9000`
- **In-Cluster URL:** `https://step-ca.step-ca.svc.cluster.local:9000`
- **Storage:** `step-ca-data-pvc` on `crobasaurusrex-nfs` (automatically included in Kopia `/stash` backups).

## First-Boot Notes

On first startup, `step-ca` initializes the root/intermediate X.509 CAs, SSH Host/User CAs, and an auto-generated password saved under `/home/step/secrets/password` on the PVC.

### Retrieve Root CA Fingerprint

```bash
kubectl exec -n step-ca deploy/step-ca -- step certificate fingerprint /home/step/certs/root_ca.crt
```

### Retrieve SSH User CA Public Key (for host `/etc/ssh/sshd_config` `TrustedUserCAKeys`)

```bash
kubectl exec -n step-ca deploy/step-ca -- cat /home/step/certs/ssh_user_ca_key.pub
```

### Bootstrap `step` CLI on a Client Machine

```bash
step ca bootstrap \
  --ca-url https://step-ca.crobasaurusrex.ryanbeales.com:9000 \
  --fingerprint <root-fingerprint>
```

### Connecting Pocket ID Later

Once Pocket ID is initialized and an OIDC client for `step-ca` is created, add the OIDC provisioner remotely:

```bash
step ca provisioner add pocket-id \
  --type OIDC \
  --client-id <client-id> \
  --client-secret <client-secret> \
  --configuration-endpoint https://id.crobasaurusrex.ryanbeales.com/.well-known/openid-configuration \
  --ssh
```
