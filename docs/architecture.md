# Architecture

User -> NSG (443 ONLY) -> Caddy (HTTPS) -> web -> api -> PostgreSQL (private)

| Tier | Service | Notes |
| --- | --- | --- |
| Edge | Caddy 2, :443 | Let's Encrypt via TLS-ALPN, HSTS & security headers, NO :80 |
| Frontend | `web` (Express + Jade), :4000 | Calls `API_HOST/api/status` on every request |
| Backend | `api` (Express), :3000 | `GET /api/status` - time from database |
| Host | Ubuntu 24.04 VM `Standard_D2als_v7` (2 vCPU, 4 GB) | Docker Compose, public IP + free DNS name |
| Database | PostgreSQL 17 Flexible Server | B1ms, 32 GB, private VNet access, TLS 1.2+, password from Key Vault |

## Terraform

Modules in `terraform/modules/`, roots in `terraform/live/`. State in Azure Storage, Entra ID auth, NO account keys.

| Root | Applied by | Resources |
| --- | --- | --- |
| `global` | `make bootstrap` (Owner) | Resource groups, CI managed identity + OIDC, RBAC, Log Analytics, activity log, action group, budget, Policy, Defender contact. NEVER destroyed, ~$0 |
| `prod` | Infrastructure workflow (CI) | Modules below. Destroyed nightly |

| Module | Resources |
| --- | --- |
| `network` | VNet, app & database subnets, NSGs (443 in, deny all), private DNS for PostgreSQL, Bastion Developer |
| `keyvault` | Key Vault (RBAC, firewall), DB password (write-only), audit log |
| `database` | PostgreSQL Flexible Server, database, CIS parameters, logs |
| `vm` | Identity + Secrets User, public IP & DNS name, Ubuntu VM (cloud-init), Azure Monitor Agent, data collection rule |
| `monitoring` | 6 metric alerts, API error log alert, availability test -> action group |

## VM

cloud-init ([template](../terraform/modules/vm/cloud-init.yaml.tftpl)) writes config & runs [vm-setup](../terraform/modules/vm/files/vm-setup.sh): Docker, auditd, swap - apt retried until mirror answers. NO app on first boot - deploy puts it. Deploy re-runs vm-setup if Docker is missing.

| Piece | What |
| --- | --- |
| `/etc/startup/app.env` | Non-secret config from Terraform: vault URI, DB host, site name |
| `app-secrets.service` | Boot & every deploy: managed identity -> Key Vault -> `/run/startup/db_password` (tmpfs) |
| `/opt/startup` | `compose.yaml` & `Caddyfile` - written by every deploy |
| Docker | syslog driver (local0), `no-new-privileges`, live-restore |
| auditd | identity, sudo, SSH, Docker, deploy dir, root commands -> syslog (local6) |
| Patching | Azure Update Manager (`AutomaticByPlatform`), reboot if required |

## Deploy

```
GitHub Actions --OIDC--> Azure --run-command--> VM: app-secrets -> docker compose pull & up --wait
```

Push model: CI decides WHEN & WHAT, approval in environment `prod`. GitOps pull (Argo CD) needs Kubernetes - see path to grow in [ADR-0004](adr/0004-single-vm-with-docker-compose.md).

[scripts/deploy.sh](../scripts/deploy.sh) sends [deploy/remote.sh](../deploy/remote.sh) with tag, compose file & Caddyfile. `up --wait` = health checks pass or deploy fails. Rollback = deploy older tag.

## Security

| Area | How |
| --- | --- |
| Credentials | NONE static: GitHub -> Azure via OIDC, VM -> Key Vault via managed identity ([ADR-0005](adr/0005-identity-and-secrets.md)) |
| Secrets | Key Vault ONLY. Password write-only - NOT in state, Git, image, disk or container config |
| Network | 443 ONLY, NO SSH from internet, DB private ([ADR-0006](adr/0006-network-and-access.md)) |
| Containers | Read-only FS, NO capabilities, non-root apps, memory & PID limits, split networks |
| Guardrails | Policy: allowed location & VM sizes (deny), CIS (audit). Defender for Cloud secure score |
| Supply chain | Actions pinned by SHA, images by digest, provenance & SBOM, Renovate |
| Pipeline | [ADR-0008](adr/0008-security-scanning.md) |

## Observability

All in `log-startup` (global - survives destroy):

| Table | Source | Example |
| --- | --- | --- |
| `Syslog` | Containers (local0), auditd (local6), auth | `Syslog \| where Facility == "local0" and ProcessName has "api"` |
| `Perf` | CPU, memory, disk | `Perf \| where CounterName == "% Used Memory"` |
| `AzureDiagnostics` | Key Vault audit, PostgreSQL logs | `AzureDiagnostics \| where OperationName == "SecretGet"` |
| `AzureActivity` | Every control-plane call: run-command, RBAC, deletes | `AzureActivity \| where OperationNameValue has "runCommand"` |

Alerts -> email: site down (availability test), VM down / CPU / memory, DB down / CPU / storage, API database errors. Budget -> email.

## Cost

~$0.11/hour running, ~$80/month if left running 24/7. Destroyed nightly ([ADR-0007](adr/0007-cost.md)).

## Azure setup

`make bootstrap` ONCE ([scripts/bootstrap.sh](../scripts/bootstrap.sh)), then Infrastructure workflow.

- State account `sttfstate<hash>` via `terraform init -backend-config` - NO subscription data in Git
- Repo variables: `AZURE_CLIENT_ID`, `AZURE_TENANT_ID`, `AZURE_SUBSCRIPTION_ID`, `TF_STATE_STORAGE_ACCOUNT`, `ADMIN_SSH_PUBLIC_KEY`. Optional `NIGHTLY_DESTROY=false`
- Environments: `prod` (required reviewer), `nightly` (scheduled destroy)
