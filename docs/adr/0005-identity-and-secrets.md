# 0005. Identity & secrets: no static credentials

- **Status:** Accepted
- **Date:** 2026-12-05

## Context

A leaked client secret, storage key or database password in Git, CI logs or Terraform state is the most common way small companies get breached. The app reads its database password from an environment variable and can't be changed (ADR-0002).

## Decision

| Who | Gets access to | How |
| --- | --- | --- |
| GitHub Actions | Azure | OIDC -> user-assigned managed identity with federated credentials per GitHub Environment (`prod`, `nightly`). NO app registration, NO client secret |
| GitHub Actions | Terraform state | Entra ID (`use_azuread_auth`). Storage account shared keys **disabled** |
| VM | Key Vault | User-assigned managed identity, `Key Vault Secrets User` on ONE vault. Created BEFORE VM - no role propagation race at first boot |
| `api` container | DB password | File in `/run/startup` (tmpfs) -> compose secret -> entrypoint wrapper exports `DBPASS`. Not in Git, image, disk or `docker inspect` |
| Admin | VM shell | Bastion + personal SSH key. Private key never leaves laptop (ADR-0006) |

- **Database password never in Terraform state:** ephemeral `random_password` -> write-only attributes (`administrator_password_wo`, `value_wo`). Rotation = bump `db_password_version`, apply, redeploy
- **Least privilege for CI:** Contributor on `rg-startup-prod` ONLY, not subscription. It may assign exactly ONE role (`Key Vault Secrets User`) - enforced by an ABAC condition on `Role Based Access Control Administrator`. CI can't grant itself anything
- **Global layer** (CI identity, RBAC, policy, budget) applied by a human Owner via `make bootstrap` - CI can't change its own permissions
- Key Vault: RBAC model, firewall default deny, allowed: app subnet (service endpoint) & current CI runner IP while Terraform runs (`scripts/infrastructure.sh` closes it on exit)
- TLS to database without app changes: `PGSSLMODE=verify-full` - `pg` reads it, certificate checked against public CA

## Consequences

- Nothing to rotate in GitHub; a fork or PR can't get Azure tokens (subject = environment)
- Write-only password means Terraform can't detect drift of the password - acceptable, Key Vault is the source of truth
- App connects as PostgreSQL administrator: separate app role needs SQL migrations the app doesn't have (ADR-0002)
