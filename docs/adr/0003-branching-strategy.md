# 0003. Branching strategy: GitFlow-lite

- **Status:** Accepted
- **Date:** 2026-12-05

## Context

The product (two applications + infrastructure) is released as a whole with a version number. Releases need a stabilization phase, production needs urgent fixes without waiting for unfinished work.

Options:

1. **Trunk-based** - only `main` + short-lived branches, release = tag. Simplest, requires feature flags & high test coverage to keep `main` always releasable
2. **Branch per environment** (`develop` -> `stage` -> `main`) - environments drift apart, merges between them become a source of bugs
3. **GitFlow-lite** - `main` (production) + `develop` (integration) + short-lived `release/*` & `hotfix/*`

## Decision

GitFlow-lite (see [CONTRIBUTING.md](../../CONTRIBUTING.md)):

- Feature PRs into `develop` - squash merge, Conventional Commits title
- `release/x.y.z` from `develop` - only fixes, release candidate images on every push
- Release & hotfix PRs into `main` - merge commit (history & image promotion rely on it)
- Back-merge `main` -> `develop` after every release
- Environments are **not** branches: they are configuration (`terraform/live/<env>`) & GitHub Environments (`prod` requires approval)

## Consequences

- Clear answer to "what is in production" - `main` & the latest tag
- Release stabilization doesn't freeze `develop`
- More ceremony than trunk-based: back-merges, two long-lived branches
- Without tests in applications, trunk-based would be risky - revisit when test coverage exists
