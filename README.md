# azure-startup-lab

[![CI](https://github.com/thejondaw/azure-startup-lab/actions/workflows/ci.yaml/badge.svg?branch=develop)](https://github.com/thejondaw/azure-startup-lab/actions/workflows/ci.yaml)
[![OpenSSF Scorecard](https://api.scorecard.dev/projects/github.com/thejondaw/azure-startup-lab/badge)](https://scorecard.dev/viewer/?uri=github.com/thejondaw/azure-startup-lab)
[![Release](https://img.shields.io/github/v/release/thejondaw/azure-startup-lab?sort=semver)](https://github.com/thejondaw/azure-startup-lab/releases)

Three-tier Node.js app for a "garage" startup on Azure: one Linux VM with Docker Compose, the rest is from Azure itself (PostgreSQL, Key Vault, Entra ID, Monitor, Policy). NO Kubernetes - two containers don't need a cluster ([ADR-0004](docs/adr/0004-single-vm-with-docker-compose.md)). ~$5-15/month as a lab (created on demand, destroyed nightly), ~$80 if left running 24/7.
Security first: inbound 443 ONLY, NO SSH from the internet, NO static credentials, secrets ONLY in Key Vault.
Apps are intentionally bad ([ADR-0002](docs/adr/0002-applications-kept-as-delivered.md)) - platform reports problems, NEVER fixes them.

## Start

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

### When Azure says no

| Error | Why | Fix |
| --- | --- | --- |
| `SkuNotAvailable`, `exceeding approved ... quota` | Size has no capacity or 0 quota on this subscription | `apply` tries next size by itself. All failed - `az vm list-usage -l <region> -o table`, pick a family with quota, add size to `VM_SIZES` in [scripts/infrastructure.sh](scripts/infrastructure.sh) & `allowed_vm_sizes` in global, `make bootstrap` |
| `LocationNotAvailableForResourceType` (Application Insights) | Service not in this region | `monitoring_location` in both `terraform/live/*/terraform.tfvars` |
| Bastion fails | Bastion Developer exists in some regions only | `bastion_enabled = false` in `terraform/live/prod/terraform.tfvars` - deploy doesn't need it |
| Deploy: `docker: command not found` | First boot setup failed | Run **Deploy** again - it repairs the VM |

Region - ONE line in `terraform/live/global/terraform.tfvars`. Change it: `destroy`, edit, `make bootstrap`, `apply`.

## Commands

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

## URLs

| What | URL |
| --- | --- |
| Site (local) | https://localhost:8443 - self-signed |
| Site (Azure) | `https://startup-<id>.<region>.cloudapp.azure.com` - Infrastructure run summary |
| Logs | Portal -> Log Analytics `log-startup` |
| Security posture | Portal -> Defender for Cloud -> Secure score, Regulatory compliance |
| Shell (break-glass) | Portal -> `vm-startup-prod` -> Connect -> Bastion |

## Map

![Architecture](docs/diagrams/architecture.png)

```
apps/               api & web - kept as delivered
deploy/             Compose stack, Caddyfile, VM deploy script
terraform/modules/  Tested modules: network, keyvault, database, vm, monitoring
terraform/live/     global (bootstrap) + prod (CI)
.github/workflows/  CI, release, infrastructure, deploy
scripts/            Bootstrap, infrastructure, deploy, version bump
docs/               Architecture, ADRs, diagrams
```

## Tools

| Tool | Role | Driven by |
| --- | --- | --- |
| Terraform | Azure: VNet, VM, PostgreSQL, Key Vault, alerts, policy | Infrastructure workflow, `make bootstrap` |
| Docker Compose | Runtime on VM, local stack, E2E | `scripts/deploy.sh`, make, CI |
| Caddy | HTTPS (Let's Encrypt), security headers | `deploy/Caddyfile` |
| az vm run-command | Deploy WITHOUT SSH - push from CI, NOT pull (no Argo CD: no Kubernetes) | Deploy, Infrastructure workflows |
| Key Vault + managed identity | DB password -> VM tmpfs | `app-secrets.service` |
| Managed identity + OIDC | GitHub -> Azure, NO client secret | `azure/login`, `ARM_USE_OIDC` |
| Azure Monitor + Log Analytics | Syslog, audit, metrics, alerts -> email | Terraform |
| Defender for Cloud, Azure Policy | Secure score, CIS audit, location & VM size guardrails | Terraform (global) |
| GHCR | Images, provenance, SBOM | CI, Release workflow |
| gitleaks, Trivy, Checkov, TFLint | Secrets & IaC - block | CI |
| actionlint, zizmor, shellcheck | Workflows & scripts - block | CI |
| hadolint | Dockerfiles - block | CI |
| CodeQL, Semgrep, SonarQube | SAST - report | CI, CodeQL workflow |
| npm audit, Dependency Review | SCA - report | CI, PR workflow |
| OWASP ZAP | DAST - report | CI (E2E) |
| Renovate | Dependency updates (NOT app npm) | Renovate app |

## Workflow

![Delivery](docs/diagrams/delivery.png)

| Branch | From | Into |
| --- | --- | --- |
| `feature/*`, `fix/*` | `develop` | `develop` (squash) |
| `release/x.y.z` | `develop` | `main` (merge commit) |
| `hotfix/x.y.z` | `main` | `main` (merge commit) |

Merge into `main` -> tag, GitHub Release, images promoted, deploy (approval), back-merge PR. Details: [CONTRIBUTING](CONTRIBUTING.md) · [Architecture](docs/architecture.md) · [ADRs](docs/adr/) · [Security](SECURITY.md)
