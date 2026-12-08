# azure-startup-lab

[![CI](https://github.com/thejondaw/azure-startup-lab/actions/workflows/ci.yaml/badge.svg?branch=develop)](https://github.com/thejondaw/azure-startup-lab/actions/workflows/ci.yaml)
[![OpenSSF Scorecard](https://api.scorecard.dev/projects/github.com/thejondaw/azure-startup-lab/badge)](https://scorecard.dev/viewer/?uri=github.com/thejondaw/azure-startup-lab)
[![Release](https://img.shields.io/github/v/release/thejondaw/azure-startup-lab?sort=semver)](https://github.com/thejondaw/azure-startup-lab/releases)

Production infrastructure for a small SaaS startup on **Microsoft Azure**: one Linux VM with Docker Compose + managed Azure services, everything in Terraform, delivered by GitHub Actions.
NO Kubernetes - two containers and modest traffic don't need a cluster ([ADR-0004](docs/adr/0004-single-vm-with-docker-compose.md)).

| | |
| --- | --- |
| App | Three-tier Node.js: Caddy (HTTPS) -> `web` -> `api` -> PostgreSQL |
| Security | Inbound 443 ONLY, NO public SSH, NO static credentials, secrets ONLY in Key Vault |
| Delivery | Release -> immutable images -> approval -> deploy over Azure API, NO SSH |
| Cost | ~$0.11/hour running, $0 destroyed. Ephemeral: created on demand, destroyed nightly |

Apps are intentionally bad ([ADR-0002](docs/adr/0002-applications-kept-as-delivered.md)) - platform reports problems, NEVER fixes them.

## Architecture

![Architecture](docs/diagrams/architecture.png)

```
User --443--> NSG --> VM: Caddy --> web --> api --TLS--> PostgreSQL (private subnet)
                          |                  ^
                          +-- managed identity --> Key Vault (DB password -> tmpfs)
GitHub Actions --OIDC--> Azure --run-command--> VM: docker compose pull & up
```

## Stack

| Area | Tools |
| --- | --- |
| Cloud | Azure VM (Ubuntu 24.04, `D2als_v7`), PostgreSQL Flexible Server, Key Vault, VNet + NSG, Bastion Developer |
| Identity | Entra ID, managed identities, GitHub OIDC federation - NO client secrets |
| IaC | Terraform (azurerm 5), modules with `terraform test`, state in Azure Storage (Entra ID auth, NO keys) |
| Runtime | Docker Compose, Caddy (Let's Encrypt), cloud-init |
| Observability | Azure Monitor, Log Analytics, Azure Monitor Agent, Application Insights availability test, alerts -> email |
| Governance | Azure Policy (location, VM size, CIS audit), Defender for Cloud, budget alerts |
| CI/CD | GitHub Actions, GHCR, GitFlow-lite, SemVer releases, approval gates |
| DevSecOps | gitleaks, Trivy, Checkov, TFLint, hadolint, actionlint, zizmor, shellcheck, CodeQL, Semgrep, OWASP ZAP, SBOM & provenance |

## Infrastructure

Two Terraform layers:

| Layer | Applied by | What | Lifetime |
| --- | --- | --- | --- |
| `global` | `make bootstrap` (human Owner) | Resource groups, CI identity + OIDC, RBAC, Log Analytics, action group, budget, Policy, Defender contact | Permanent, ~$0 |
| `prod` | Infrastructure workflow (CI) | Modules below | Ephemeral, destroyed nightly |

| Module | Resources |
| --- | --- |
| `network` | VNet, app & database subnets, NSGs (443 in, deny all), private DNS, Bastion Developer |
| `keyvault` | Key Vault (RBAC, firewall), DB password - write-only, NEVER in state |
| `database` | PostgreSQL 17, private VNet access, TLS 1.2+, CIS parameters |
| `vm` | Ubuntu VM (Trusted Launch, encryption at host, platform patching), identity, public IP + DNS name, monitoring agent |
| `monitoring` | 6 metric alerts, API error log alert, availability test |

| Concern | How |
| --- | --- |
| Network | Only 443 open. Deploy via `az vm run-command`, debug via Bastion - zero management ports ([ADR-0006](docs/adr/0006-network-and-access.md)) |
| Secrets | VM reads DB password from Key Vault with managed identity into tmpfs. NOT in Git, state, image or disk ([ADR-0005](docs/adr/0005-identity-and-secrets.md)) |
| Containers | Read-only FS, NO capabilities, non-root, memory & PID limits, split networks |
| Guardrails | Policy DENIES other regions & VM sizes, audits CIS. Budget $30/month with alerts |
| Logs | Containers, auditd & activity log -> Log Analytics. Survives destroy |
| Cost | Production-class VM, cost controlled by running less ([ADR-0007](docs/adr/0007-cost.md)) |

Details: [Architecture](docs/architecture.md) · [ADRs](docs/adr/) · [Security](SECURITY.md)

## Delivery

![Delivery](docs/diagrams/delivery.png)

| Branch | From | Into |
| --- | --- | --- |
| `feature/*`, `fix/*` | `develop` | `develop` (squash) |
| `release/x.y.z` | `develop` | `main` (merge commit) |
| `hotfix/x.y.z` | `main` | `main` (merge commit) |

- Every PR: tests, E2E through Caddy, ALL scanners. Blocking scanners fail the PR
- Release branch builds `x.y.z-rc.<sha>` images. Merge into `main` promotes the SAME images to `x.y.z` - NEVER rebuilt
- Deploy waits for approval in environment `prod`. Rollback = deploy previous tag

Details: [CONTRIBUTING](CONTRIBUTING.md) · [ADR-0003](docs/adr/0003-branching-strategy.md)

## Repository

```
apps/               api & web - kept as delivered
deploy/             Compose stack, Caddyfile, VM deploy script
terraform/modules/  Tested modules: network, keyvault, database, vm, monitoring
terraform/live/     global (bootstrap) + prod (CI)
.github/workflows/  CI, release, infrastructure, deploy, security
scripts/            Bootstrap, infrastructure, deploy, version bump
docs/               Architecture, ADRs, diagrams
```

| Workflow | Trigger | What |
| --- | --- | --- |
| CI | Push, PR | Build, test, E2E, scanners. Push - images to GHCR |
| PR | PR | Labels, dependency review |
| Release | Merge into `main` | Tag, GitHub Release, promote images, deploy |
| Deploy | Release, manual | Version -> VM, after approval |
| Infrastructure | Manual, nightly | `apply`, `stop`, `start`, `destroy` |
| CodeQL, Scorecard, Security | Push, weekly | SAST, supply chain posture, full scan |

## Getting started

### Local

Ubuntu / Debian:

```shell
sudo apt update && sudo apt install -y git make curl docker.io docker-compose-v2
sudo usermod -aG docker "$USER" && newgrp docker
git clone https://github.com/thejondaw/azure-startup-lab.git && cd azure-startup-lab
make up && make e2e
```

macOS:

```shell
xcode-select --install
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
brew install --cask docker && open -a Docker
git clone https://github.com/thejondaw/azure-startup-lab.git && cd azure-startup-lab
make up && make e2e
```

### Azure

~$0.11/hour running, ~$0 destroyed. Budget alert at $30/month.

1. Azure Pay-As-You-Go subscription (free account works after upgrade). Install `az`, `terraform`, `gh`, `jq`.

   Ubuntu / Debian:

   ```shell
   curl -sL https://aka.ms/InstallAzureCLIDeb | sudo bash
   curl -fsSL https://apt.releases.hashicorp.com/gpg | sudo gpg --dearmor -o /usr/share/keyrings/hashicorp.gpg
   echo "deb [signed-by=/usr/share/keyrings/hashicorp.gpg] https://apt.releases.hashicorp.com $(lsb_release -cs) main" | sudo tee /etc/apt/sources.list.d/hashicorp.list
   sudo apt update && sudo apt install -y terraform gh jq
   ```

   macOS:

   ```shell
   brew install azure-cli gh jq hashicorp/tap/terraform
   ```

2. Once per subscription (you need **Owner**):

   ```shell
   az login
   gh auth login
   ssh-keygen -t ed25519                         # Skip if ~/.ssh/id_ed25519 exists - break-glass ONLY
   make bootstrap ALERT_EMAIL=you@example.com    # Providers, state, CI identity, budget, policy, repo variables
   ```

3. GitHub -> Actions -> **Infrastructure** -> Run workflow (branch `main`), or from terminal:

   ```shell
   gh workflow run infrastructure.yaml --ref main -f action=apply
   ```

   | Action | Then | Result |
   | --- | --- | --- |
   | `apply` | Review deployments -> Approve | ~15 min. Creates everything & deploys `VERSION` |
   | `stop` / `start` | Approve | VM deallocated & PostgreSQL stopped - data kept, ~$0.02/hour (disks & IP) |
   | `destroy` | Approve | Everything in `rg-startup-prod` deleted, $0. Also nightly at 08:00 UTC |

4. Open the site. URL is NEW after every `apply`:

   - GitHub: Actions -> last **Infrastructure** run -> **Summary**
   - Terminal: `az vm show -d -g rg-startup-prod -n vm-startup-prod --query fqdns -o tsv`

### Troubleshooting

| Error | Why | Fix |
| --- | --- | --- |
| `SkuNotAvailable`, `exceeding approved ... quota` | Size has no capacity or 0 quota on this subscription | `apply` tries next size by itself. All failed - `az vm list-usage -l <region> -o table`, pick a family with quota, add size to `VM_SIZES` in [scripts/infrastructure.sh](scripts/infrastructure.sh) & `allowed_vm_sizes` in global, `make bootstrap` |
| `LocationNotAvailableForResourceType` (Application Insights) | Service not in this region | `monitoring_location` in both `terraform/live/*/terraform.tfvars` |
| Bastion fails | Bastion Developer exists in some regions only | `bastion_enabled = false` in `terraform/live/prod/terraform.tfvars` - deploy doesn't need it |
| Deploy: `docker: command not found` | First boot setup failed | Run **Deploy** again - it repairs the VM |

Region - ONE line in `terraform/live/global/terraform.tfvars`. Change it: `destroy`, edit, `make bootstrap`, `apply`.

### Commands

| Command | What |
| --- | --- |
| `make up` / `down` | Local production stack start / stop & delete database |
| `make e2e` | Caddy HTTPS -> web -> api -> database |
| `make check` | ALL checks CI runs |
| `make security` | Blocking scans: secrets, IaC, Dockerfiles, workflows, scripts |
| `make sast` | App code report (Semgrep, npm audit) |
| `make bootstrap ALERT_EMAIL=` | One-time Azure setup |
| `make bump VERSION=x.y.z` | Version everywhere (release branch) |
| `make help` | All targets |

### URLs

| What | URL |
| --- | --- |
| Site (local) | https://localhost:8443 - self-signed |
| Site (Azure) | `https://startup-<id>.<region>.cloudapp.azure.com` - Infrastructure run summary |
| Logs | Portal -> Log Analytics `log-startup` |
| Security posture | Portal -> Defender for Cloud -> Secure score, Regulatory compliance |
| Shell (break-glass) | Portal -> `vm-startup-prod` -> Connect -> Bastion |
