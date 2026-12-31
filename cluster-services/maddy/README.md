# Maddy SMTP Relay

In-cluster SMTP relay forwarding permitted external recipients through AWS SES (`us-west-2`) and delivering `*@ryanbeales.com` locally.

## Allowed External Recipients Secret

External recipients permitted to relay through AWS SES are loaded from the `maddy-allowed-recipients` Secret (`allowed-recipients.txt`, one email address per line) via Maddy's `destination_in file` lookup table. Because the Secret is mounted as a directory (not `subPath`), Maddy automatically reloads changes within ~15 seconds without needing a pod restart.

Create or update the Secret (bash):

```bash
kubectl create secret generic maddy-allowed-recipients \
  -n maddy \
  --from-literal=allowed-recipients.txt="$(printf '%s\n' 'user1@example.com' 'user2@example.com')" \
  --dry-run=client -o yaml | kubectl apply -f -
```
