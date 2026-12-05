# Contributing

## Branches

| Branch | Created from | Merged into | Purpose |
| --- | --- | --- | --- |
| `main` | - | - | Production. Every commit = released version |
| `develop` | `main` | - | Next release |
| `feature/*`, `fix/*` | `develop` | `develop` (squash) | One logical change |
| `release/x.y.z` | `develop` | `main` (merge commit) | Stabilization - fixes ONLY |
| `hotfix/x.y.z` | `main` | `main` (merge commit) | Urgent production fix |

`main` & `develop`: PRs ONLY, green **CI OK**, NO force-push.

```
feature/login       ●───●
                   /     \ squash
develop    ●──────●───────●────────────────●───▶
                           \              / back-merge
release/1.1.0               ●───●───●    /
                            bump  fix \  /
main       ●─────────────────────────●──────────▶
         v1.0.0                    v1.1.0
```

## Everyday

```shell
git switch develop && git pull
git switch -c feature/short-description
make check
git commit -m "feat: Add rate limit to Caddy"
git push -u origin feature/short-description
gh pr create --base develop --fill
```

PR title becomes squash commit - Conventional Commits.

## Commits

`<type>(<optional scope>): <Capitalized subject>` - ≤50 chars, NO period. Breaking: `feat!: ...`

| Type | When | Release notes |
| --- | --- | --- |
| `feat` | New functionality | 🚀 Features |
| `fix`, `perf` | Bug fix, performance | 🐛 Bug Fixes |
| `docs` | Docs ONLY | 📝 Documentation |
| `refactor`, `test`, `build`, `ci`, `chore`, `revert` | Everything else | 🧰 Maintenance |

## Versioning

SemVer. MAJOR - breaking, MINOR - feature, PATCH - fix (hotfix ALWAYS PATCH).
Source of truth: [`VERSION`](VERSION). `make bump VERSION=x.y.z` updates it everywhere.

## Release

```shell
git switch develop && git pull
git switch -c release/1.2.0
make bump VERSION=1.2.0
git commit -am "chore(release): 1.2.0"
git push -u origin release/1.2.0
gh pr create --base main --title "chore(release): 1.2.0" --body "Release 1.2.0"
```

1. Every push builds `1.2.0-rc.<sha>` images. Fixes ONLY (`fix/*` PRs into release branch).
2. Merge into `main` with **Create a merge commit**.
3. [Release workflow](.github/workflows/release.yaml): rc image -> `1.2.0` (NOT rebuilt), tag `v1.2.0`, GitHub Release, back-merge PR.
4. [Deploy workflow](.github/workflows/deploy.yaml) waits for approval in Environment `prod`, then deploys `1.2.0` to the VM (skipped if environment is down).
5. Merge back-merge PR with **Create a merge commit**.

Rollback: Actions -> **Deploy** -> tag `1.1.0`. Images are never rebuilt - previous version is exactly what ran before.

## Hotfix

```shell
git switch main && git pull
git switch -c hotfix/1.2.1
make bump VERSION=1.2.1
git commit -am "chore(release): 1.2.1"
git commit -am "fix(api): Handle empty database response"
git push -u origin hotfix/1.2.1
gh pr create --base main --title "fix: Hotfix 1.2.1"
```

Then same as release.

## Images

| Branch | Tag | Published |
| --- | --- | --- |
| Pull request | - | NO (build & scan ONLY) |
| `develop` | `dev-<sha>` | Yes |
| `release/*`, `hotfix/*` | `<version>-rc.<sha>` | Yes |
| `main` | `<version>` | Promoted from rc |

`ghcr.io/thejondaw/azure-startup-lab/<app>` - public, published tag NEVER rebuilt. Verify:

```shell
gh attestation verify oci://ghcr.io/thejondaw/azure-startup-lab/api:<tag> --repo thejondaw/azure-startup-lab
```

## Tests

| Level | Where | Runs |
| --- | --- | --- |
| Unit | `apps/*/tests/unit/` | CI, `make app-test` |
| Integration | `apps/api/tests/integration/` - real PostgreSQL | CI, `make app-test-integration` |
| E2E | `deploy/compose.yaml` (production stack) + PostgreSQL container: Caddy HTTPS -> web -> api -> database | CI, `make up && make e2e` |
| Smoke | Built image starts, answers, stops on SIGTERM | CI |

Known bugs = `test.failing(...)` ([ADR-0002](docs/adr/0002-applications-kept-as-delivered.md)). Jest says it passes - bug fixed, make it `test(...)`.

## Security

Platform code (Terraform, Compose, Dockerfiles, workflows, scripts): ANY finding blocks. Fix it or accept with reason in `.checkov.yaml`, `.trivyignore.yaml`, `.tflint.hcl`, `.hadolint.yaml`.
App code: report ONLY ([ADR-0008](docs/adr/0008-security-scanning.md)).

Local tools for `make check`: Node.js 22, Docker with compose, Terraform, TFLint, gitleaks, Checkov, Trivy, hadolint, actionlint, zizmor, shellcheck, Semgrep.
