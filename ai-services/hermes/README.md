# Hermes Agent

Runs the [Nous Research Hermes Agent](https://github.com/NousResearch/Hermes-Agent) inside Kubernetes. It is configured to run agentic loops and automate tasks within the cluster and your GitHub repositories.

## Architecture & Capabilities

* **Model Backend:** Connects via LiteLLM (`http://litellm.litellm.svc.cluster.local:4000/v1`) using the `agent` model route (backed by `tensormmu-qwen4-35b-a3b` running `Qwen/Qwen4-35B-A3B`) with a context window size of **65,536 (64k) tokens**.
* **Kubernetes Control (`kubectl`)**: The container automatically downloads and installs `kubectl` (`v1.35.0`) on startup. It is mounted into the shared persistent volume directory (`/opt/data/.local/bin/kubectl`) and exists on the default shell `PATH`.
* **Optional Python Deps**: The `configure-hermes` init container installs `numpy` into `/opt/data/py-extra` (the persistent NFS volume) on startup. The main container sets `PYTHONPATH=/opt/data/py-extra`, which reaches the s6-supervised hermes processes, so the venv python can import it. `/opt/hermes/.venv` itself is the ephemeral, root-owned image layer, so deps are intentionally installed to the volume rather than into the venv. This is what lets the Holographic memory plugin's HRR algebra and contradiction detection run.
* **RBAC Permissions**: Hermes is bound to a custom ServiceAccount (`hermes`) and a ClusterRole (`hermes-cluster-reader`) that grants:
  - Read-only access (`get`, `list`, `watch`) to cluster-wide and namespaced resources (pods, configmaps, namespaces, deployments, ingress, gateways, ArgoCD applications, etc.) across **all namespaces**.
  - **Secrets are explicitly excluded** from read access to maintain cluster security.
  - Pod execution privileges (`create`/`get` on `pods/exec`) so it can run commands inside containers.

---

## Setup & Prerequisites

Before deploying the Hermes agent via ArgoCD, you **must** configure a GitHub Personal Access Token (classic) to allow it to interact with your code repositories.

### 1. Generate GitHub Personal Access Token (PAT)
1. In your GitHub account settings, navigate to **Settings** > **Developer Settings** > **Personal access tokens** > **Tokens (classic)**.
2. Click **Generate new token (classic)**.
3. Name it (e.g., `hermes-agent-k8s`) and select the **`repo`** scope.
4. Generate the token and copy it.
5. Create the Kubernetes secret:
```bash
kubectl create secret generic hermes-github-secret -n hermes --from-literal=GITHUB_TOKEN=ghp_YO...
```
*(The `deployment.yaml` references this secret and exposes it to the agent as the `GITHUB_TOKEN` environment variable).*

### 2. Create Kubernetes Secret (Webapp Auth)
To secure the Hermes Webapp (port `9120`), provide a basic auth username and password. We recommend generating a strong password using `openssl`:

```bash
kubectl create secret generic hermes-dashboard-secret -n hermes \
  --from-literal=username=admin \
  --from-literal=password=$(openssl rand -base64 16)
```
*(The `deployment.yaml` references this secret via `HERMES_DASHBOARD_BASIC_AUTH_USERNAME` and `HERMES_DASHBOARD_BASIC_AUTH_PASSWORD`, which the gateway Webapp uses for its sign-in gate. You can also register Nous Portal OAuth for the official Mobile/Desktop apps via `hermes auth add nous` and `hermes webapp register --public-url https://hermes.crobasaurusrex.ryanbeales.com`.)*

### 3. Create Kubernetes Secret (API Server Key)
To secure the internal OpenAI-compatible Hermes Gateway API server (port `8642`), configure an API server key:

```bash
kubectl create secret generic hermes-api-secret -n hermes \
  --from-literal=API_SERVER_KEY=$(openssl rand -hex 32)
```
*(The `deployment.yaml` references this secret for `API_SERVER_KEY`.)*

### 4. Create Kubernetes Secret (Google Workspace Credentials)
To allow Hermes to access Google Workspace (Tasks, Calendar, Drive, etc.), create a secret containing your OAuth client JSON:

```bash
kubectl create secret generic hermes-google-secret -n hermes \
  --from-file=credentials.json=./credentials.json
```
*(The `deployment.yaml` mounts this secret and copies it to `/opt/data/credentials.json` for persistent agent access).*

### 5. Create Kubernetes Secret (Google Maps API Key)
To allow Hermes to access Google Maps Platform APIs (Places, Routes, Geocoding), create a secret containing your Maps API key:

```bash
kubectl create secret generic hermes-google-maps-secret -n hermes \
  --from-literal=GOOGLE_MAPS_API_KEY=AIzaSy...
```
*(The `deployment.yaml` injects this as the `GOOGLE_MAPS_API_KEY` environment variable and writes it into `/opt/data/.env`).*

### 6. Adding SearXNG MCP Support
If you want to enable SearXNG search capabilities, add the MCP server to your Hermes configuration. 

Run the following command from a terminal with `hermes` access (e.g., within the cluster):

```bash
hermes mcp add searxng --command npx --args mcp-searxng --env SEARXNG_URL=http://searxng.searxng.svc.cluster.local:8080
```

The agent uses the [Aphrodite platform](https://github.com/NousResearch/Aphrodite) to power its tool integrations.

---

## Web & Client Interfaces

* **Hermes Webapp (Built-in Gateway Listener)**: Accessible at `https://hermes.crobasaurusrex.ryanbeales.com` (canonical `webapp.public_url`) or `https://hermes.crobceratops.ryanbeales.com` (Port `9120`). Powers the browser workspace, the official **Hermes Desktop** app (Remote Machine connection), and the official **Hermes Mobile** app.
* **Gateway API Server (Internal ClusterIP)**: Exposed internally on `hermes.hermes.svc.cluster.local:8642` (OpenAI-compatible API, authenticated via `hermes-api-secret`).

