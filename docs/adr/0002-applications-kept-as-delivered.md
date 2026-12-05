# 0002. Applications are kept as delivered

- **Status:** Accepted
- **Date:** 2026-12-05

## Context

`apps/api` & `apps/web` imitate code handed over by a development team: outdated & vulnerable dependencies, lint errors, no tests. The goal of this repository is the platform (infrastructure, CI/CD, operations), not application code.

## Decision

- Application source code & npm dependencies are not changed (Renovate ignores npm)
- CI **detects and reports** every problem (ESLint, Prettier, Trivy, smoke test, SonarQube) but doesn't block - `strict: false` in `.github/workflows/ci.yaml`
- Tests are added next to the code (`apps/*/tests/`) without changing it. Known bugs are documented as `test.failing(...)`: the test describes correct behavior and is expected to fail - CI stays green, and when a bug is fixed Jest reports it so the test becomes a normal one
- Packaging is owned by the platform: Dockerfiles are hardened (pinned digest, non-root, no package managers in runtime, `tini`); `deploy/compose.yaml` adds what the app lacks without touching code - TLS to the database via `PGSSLMODE`, password from a file via entrypoint wrapper, read-only filesystem, no capabilities

## Consequences

- Pipelines stay green while showing real findings in job summaries
- In a real team `strict: true` makes the same checks blocking - a one-line change per application
