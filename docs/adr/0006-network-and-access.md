# 0006. Network & access: 443 only, no SSH

- **Status:** Accepted
- **Date:** 2026-12-05

## Context

An open SSH port is scanned within minutes of VM creation. Classic setup - jump host or VPN - costs money and adds a server to patch. Deploys still need to run commands on the VM.

## Decision

| Path | How | Exposed to internet |
| --- | --- | --- |
| Users -> site | NSG allows TCP 443 ONLY -> Caddy | 443 |
| Certificate | TLS-ALPN challenge on 443. NO port 80, NO HTTP redirect | - |
| Deploy | `az vm run-command` (VM agent, Azure control plane) - RBAC + Activity Log | none |
| Debug | Bastion **Developer** (free) in portal -> SSH from Azure platform IP `168.63.129.16` ONLY | none |
| VM -> Key Vault | Service endpoint on app subnet | - |
| VM -> PostgreSQL | Private access (delegated subnet, private DNS), NSG 5432 from app subnet ONLY | none |

- Explicit deny-all inbound rule in every NSG - default rules allow all VNet traffic
- Compose networks split: Caddy can't reach `api`, only `web`
- SSH: keys only, no root, no forwarding (`sshd_config.d`). Commands of logged-in humans audited (`auditd` -> Log Analytics)
- VM patched by Azure (`patch_mode = AutomaticByPlatform`), Trusted Launch (secure boot, vTPM), encryption at host

## Consequences

- Zero management ports open; every admin action is an Azure API call with identity & audit log
- Bastion Developer exists only in some regions (region in `terraform/live/global/terraform.tfvars`) - elsewhere `bastion_enabled = false`, run-command still works
- run-command output is limited to 4 KB, one command at a time per VM - fine for deploy
- No WAF: Caddy security headers, NSG & small attack surface instead. Front Door + WAF = first upgrade when there is revenue
