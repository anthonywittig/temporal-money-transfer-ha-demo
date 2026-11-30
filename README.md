> **This repository has moved to [temporal-sa/temporal-demo-ha-failover-gcp](https://github.com/temporal-sa/temporal-demo-ha-failover-gcp).** This copy is no longer maintained.

# Temporal Money Transfer: HA / DR Demo

Money transfers that keep running while a **Temporal Cloud** Namespace fails over between two **GCP** regions.

- **Workflow:** `withdraw` → 10s pause → `deposit`, written in .NET.
- **Workers:** the same .NET image in a GKE cluster in each region. They use the **Active/Hot-Passive** pattern: each fleet connects to its own region's Regional Endpoint, and passive poller forwarding is disabled, so only the active region's workers process tasks.
- **Failover:** one button on a local TypeScript dashboard calls the Cloud Ops API. It works in either direction.
- **Metrics:** workers expose Prometheus metrics, Google Managed Prometheus collects them, and the dashboard charts them.
- **Infra:** Terraform for the Temporal Cloud HA Namespace, service accounts and API keys, GKE, Artifact Registry and GMP.

![The dashboard during a failover from gcp-us-east4 to gcp-us-central1](docs/images/dashboard-failover.png)

*The dashboard during a failover from us-east4 to us-central1. 130 transfers were started one per second, and the failover was triggered 30s in, once east was at full rate. The amber lines mark when Temporal Cloud started and completed the failover. Work stops in east (green) and continues in central (blue), which is still processing at full rate when the failover completes. Nine transfers withdrew in one region and deposited in the other.*

## Architecture

```
                 Temporal Cloud Namespace (API key auth, public connectivity)
   +----------------------------------------------------------------------+
   |  gcp-us-east4 (ACTIVE)  ===== async replication =====>  gcp-us-central1 (PASSIVE)  |
   +----------------------------------------------------------------------+
            ^ regional endpoint                          ^ regional endpoint
            |                                            |
   +--------+----------+                       +---------+---------+
   | GKE us-east4      |                       | GKE us-central1   |
   |  .NET workers     |  <-- busy             |  .NET workers     |  <-- hot standby
   |  /metrics         |                       |  /metrics         |      (NamespaceNotActive)
   +--------+----------+                       +---------+---------+
            |          Google Managed Prometheus         |
            +-------------------+  +---------------------+
                                v  v
                  +------------------------------+
                  | Dashboard (runs locally)     |
                  |  active region | throughput  |
                  |  [Start N] [Fail over to X]  |
                  +------------------------------+
```

After a failover, the roles swap: central becomes busy, east goes on standby, and in-flight transfers finish in central.

## Repository layout

| Path | What |
|---|---|
| `infra/bootstrap/` | Terraform: GCS bucket for remote state |
| `infra/main/` | Terraform: Temporal Cloud HA namespace, service accounts and API keys, Artifact Registry, one GKE Autopilot cluster per region |
| `infra/workloads/` | Terraform: worker Deployment, API key Secret and GMP PodMonitoring in each cluster |
| `worker/` | .NET solution: workflow, activities, worker host, tests |
| `dashboard/` | TypeScript: local API server and web UI |
| `scripts/` | Helper scripts (HA settings, image build/push, dashboard env) |
| `DEMO.md` | Talk track and run of show |

## Prerequisites

- A Temporal Cloud account and an API key for a user or service account that can create namespaces (Account Owner, Global Admin or Developer role)
- A GCP project with billing enabled
- [`gcloud`](https://cloud.google.com/sdk/docs/install) logged in (`gcloud auth login` and `gcloud auth application-default login`)
- [`terraform`](https://developer.hashicorp.com/terraform/install) 1.6 or newer
- [`temporal`](https://docs.temporal.io/cli) CLI with the cloud extension (`temporal cloud`)
- Docker, `kubectl`, `gke-gcloud-auth-plugin` and `jq`
- .NET SDK 9 and Node.js 22 (see `.tool-versions`)

## Secrets

This repo is public. Terraform state contains API key tokens, so it lives in a GCS bucket and is never stored locally in the repo. `.env*` and `*.tfvars` files are git-ignored, and gitleaks runs in CI. An optional local pre-commit hook is available: `pre-commit install`.

## Setup

> Verified end to end on GCP (us-east4 ⇄ us-central1): 50 in-flight transfers fail over and complete in the other region, in both directions.

```bash
export PROJECT_ID=my-gcp-project
export TEMPORAL_CLOUD_API_KEY=...        # account-level key that can create namespaces

# 1. Remote state bucket (local state, no secrets)
terraform -chdir=infra/bootstrap init
terraform -chdir=infra/bootstrap apply -var project_id=$PROJECT_ID
export STATE_BUCKET=$(terraform -chdir=infra/bootstrap output -raw state_bucket)

# 2. Temporal Cloud namespace, service accounts and keys, VPC + Cloud NAT, Artifact Registry,
#    GKE clusters (also runs scripts/ha-settings.sh to disable passive poller forwarding).
#    First copy infra/main/terraform.example.tfvars to infra/main/terraform.tfvars (git-ignored)
#    and set namespace_name (required, unique in the Temporal Cloud account, e.g. your initials
#    plus "-ha-demo"). Optionally set namespace_tags (e.g. an owner) or regions.
#    Regions can't be changed after the namespace exists.
terraform -chdir=infra/main init -backend-config="bucket=$STATE_BUCKET"
terraform -chdir=infra/main apply -var project_id=$PROJECT_ID
temporal cloud namespace ha get --api-key "$TEMPORAL_CLOUD_API_KEY" \
  --namespace "$(terraform -chdir=infra/main output -raw namespace_id)"
#    -> one active region, replica Activated, passive poller forwarding disabled

# 3. Worker image
IMAGE=$(scripts/build-push.sh "$(terraform -chdir=infra/main output -raw image_repository)" | tail -1)

# 4. Workers in both regions (Deployment, Secret, PodMonitoring)
terraform -chdir=infra/workloads init -backend-config="bucket=$STATE_BUCKET"
terraform -chdir=infra/workloads apply -var state_bucket=$STATE_BUCKET -var worker_image=$IMAGE

# 5. Dashboard
scripts/write-dashboard-env.sh
gcloud auth application-default login
(cd dashboard && npm install && npm start)   # http://localhost:3000
```

Replication for a new namespace can take a few minutes. The dashboard disables the failover button until the replica is ready.

## Failover from the CLI (backup for the dashboard button)

```bash
NS=$(terraform -chdir=infra/main output -raw namespace_id)
temporal cloud namespace ha get --api-key "$TEMPORAL_CLOUD_API_KEY" --namespace "$NS"
temporal cloud namespace ha failover --api-key "$TEMPORAL_CLOUD_API_KEY" --namespace "$NS" --region gcp-us-central1
# It prompts for confirmation. In scripts, add --auto-confirm or the command waits forever.
```

## Teardown

```bash
terraform -chdir=infra/workloads destroy -var state_bucket=$STATE_BUCKET -var worker_image=unused
terraform -chdir=infra/main destroy -var project_id=$PROJECT_ID
terraform -chdir=infra/bootstrap destroy -var project_id=$PROJECT_ID
```

This removes the clusters, namespace, service accounts, keys, registry and state bucket.

## Status and maintainers

This is a demo maintained by Temporal Solution Architects. It shows the HA failover behavior; it is not a production reference architecture. Questions and fixes are welcome as issues or pull requests.

## License

[MIT](LICENSE)
