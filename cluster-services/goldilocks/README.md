# Goldilocks & VPA Recommender

Provides right-sizing recommendations for CPU and memory `requests`/`limits` across all cluster workloads in **read-only** mode.

## How It Works

- Deploys `fairwinds-stable/vpa` with **only `recommender` enabled** (`updater` and `admissionController` are disabled, so VPA never modifies or restarts running pods).
- Deploys `fairwinds-stable/goldilocks` with `on-by-default: true`, automatically creating `updateMode: Off` VPA objects for workloads across all namespaces.
- Exposes the Goldilocks dashboard at `https://goldilocks.crobasaurusrex.ryanbeales.com` and `https://goldilocks.crobceratops.ryanbeales.com`.

To opt a specific namespace out of Goldilocks recommendations, add the label `goldilocks.fairwinds.com/enabled: "false"` to its `Namespace` manifest.
