# 0008. Security scanning & accepted risks

- **Status:** Accepted
- **Date:** 2026-12-05

## Context

Report-only scanners are ignored: findings pile up, nobody reads job logs, a new real problem drowns in old accepted ones. Secrets deleted from the current tree stay in Git history - a file-based scan never sees them.

## Decision

DevSecOps pipeline with two rules:

1. **Platform code** (Terraform, Compose, Dockerfiles, workflows, scripts, secrets) is ours - every scanner **blocks**. The current state is a reviewed baseline, each accepted finding has a written reason
2. **Application code** (`apps/`) is kept as delivered (ADR-0002) - every scanner **reports** (job summary, Security -> Code scanning, artifacts) but doesn't block. `strict: true` turns the app gates on

| Stage | Tool | Scope | Accepted findings | Blocks |
| --- | --- | --- | --- | :---: |
| Secrets | gitleaks | whole git history | - | ✅ |
| Secrets | Trivy, GitHub push protection | current files, every push | - | ✅ |
| IaC | Checkov | Terraform, Dockerfiles, GitHub Actions | `.checkov.yaml` | ✅ |
| IaC | Trivy config (tfsec successor) | Terraform, Dockerfiles | `.trivyignore.yaml` | ✅ |
| IaC | TFLint (azurerm ruleset), `terraform test` | Terraform | `.tflint.hcl` | ✅ |
| Runtime | E2E start of production stack, `make stack-lint` | `deploy/` | - | ✅ |
| Dockerfile | hadolint | Dockerfiles | `.hadolint.yaml` | ✅ |
| Pipeline | actionlint, zizmor, shellcheck | GitHub Actions, scripts, cloud-init scripts | - | ✅ |
| Posture | OpenSSF Scorecard | repository settings & practices | - | report |
| SAST | CodeQL, Semgrep, SonarQube | application code | - | report |
| SCA | npm audit, Dependency Review | application dependencies | - | report |
| Container | Trivy image | built images | - | report |
| DAST | OWASP ZAP baseline | running production stack (docker compose) | - | report |
| Cloud posture | Defender for Cloud (free CSPM), CIS initiative (audit) | deployed Azure resources | - | report |
| Supply chain | SBOM (CycloneDX) & build provenance attestations | published images | - | - |

- tfsec is not used separately: it was merged into Trivy (`trivy config`), which is already in the pipeline
- Findings are uploaded as SARIF to GitHub code scanning (Security -> Code scanning)
- Cheap real fixes are made instead of accepting: explicit deny-all NSG rules, Key Vault firewall, write-only DB password, TLS 1.2 minimum on PostgreSQL, CIS logging parameters, Trusted Launch, read-only containers without capabilities
- A new platform finding is either fixed or accepted in a PR that changes an ignore file - the reason is reviewed like code
- Accepted risks follow ADR-0007 (cost), ADR-0006 (network) & ADR-0002 (application kept as delivered)

## Consequences

- CI is red on any new finding - security debt can't grow silently
- Ignore files show the complete list of accepted risks in one place
- Scanner updates can bring new rules and turn CI red without code changes - weekly `Security` workflow shows it early
