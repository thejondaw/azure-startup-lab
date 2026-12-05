# 0001. Record architecture decisions

- **Status:** Accepted
- **Date:** 2026-12-05

## Context

Many choices in this repository look "wrong" without context: one VM instead of Kubernetes, no load balancer, the app connecting as database administrator. Without written reasons every reviewer asks the same questions, and the reasons are forgotten.

## Decision

Significant decisions are recorded as ADRs in `docs/adr/` (format by Michael Nygard). An ADR is written when a decision affects architecture, security, cost or the way of working, and is hard to reverse.

## Consequences

- Reasons survive people and time
- Trade-offs are visible: a reviewer sees what was rejected and why
- A little overhead for every significant change
