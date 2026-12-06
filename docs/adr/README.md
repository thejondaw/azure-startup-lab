# Architecture Decision Records

Short documents that capture an important decision: context, the decision itself and its consequences. Decisions are not edited after acceptance - a new ADR supersedes the old one.

| ADR | Title | Status |
| --- | ----- | ------ |
| [0001](0001-record-architecture-decisions.md) | Record architecture decisions | Accepted |
| [0002](0002-applications-kept-as-delivered.md) | Applications are kept as delivered | Accepted |
| [0003](0003-branching-strategy.md) | Branching strategy: GitFlow-lite | Accepted |
| [0004](0004-single-vm-with-docker-compose.md) | Single VM with Docker Compose | Accepted |
| [0005](0005-identity-and-secrets.md) | Identity & secrets: no static credentials | Accepted |
| [0006](0006-network-and-access.md) | Network & access: 443 only, no SSH | Accepted |
| [0007](0007-cost.md) | Cost: production-class sizes, ephemeral environment | Accepted |
| [0008](0008-security-scanning.md) | Security scanning & accepted risks | Accepted |

New ADR: copy [template.md](template.md), next number, PR title `docs(adr): ...`.
