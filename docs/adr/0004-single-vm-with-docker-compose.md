# 0004. Single VM with Docker Compose

- **Status:** Accepted
- **Date:** 2026-12-05

## Context

A startup with two Node.js services, one database, no traffic yet and almost no money. It needs HTTPS, a managed database, secrets, logs and alerts - not autoscaling.

Options on Azure:

| Option | ~ USD/month | Why not |
| --- | --- | --- |
| AKS | 70+ (nodes, load balancer, public IP) | Cluster to operate for two containers. Free control plane still needs nodes & LB |
| Container Apps | 0-15 | Good fit later. Hides the network & OS - nothing to learn about VNet, NSG, patching, VM identity |
| App Service (Linux, containers) | 13+ (B1) | Free tier F1 can't run custom containers |
| **VM + Docker Compose** | **~58 24/7, cents per session** | Server to patch - solved by platform patching |
| Windows Server VM | 2x Linux price | License cost; Linux containers need WSL/Hyper-V; Node.js startup runs Linux |

## Decision

- One Ubuntu 24.04 VM, `Standard_D2als_v7` (2 vCPU AMD, 4 GB, no CPU credits), Docker Compose from the distribution
- Stack: Caddy (HTTPS, Let's Encrypt via TLS-ALPN on 443) -> `web` -> `api`. Same `deploy/compose.yaml` runs locally and in CI E2E
- Everything else is a managed Azure service: PostgreSQL Flexible Server, Key Vault, Monitor, Policy, Defender
- NO Application Gateway / Front Door / load balancer - Caddy terminates TLS on the VM's public IP
- Free DNS name `<label>.<region>.cloudapp.azure.com` - no domain to buy

## Consequences

- One small VM to pay for, one place to look when something breaks
- Single point of failure: VM restart = minutes of downtime. Accepted until there are users
- Path to grow: same images -> Container Apps or AKS (+ Argo CD for GitOps); Compose file documents the contract (env, health checks, secrets)
- 4 GB RAM: memory limits per container, swap as burst buffer; `vm-memory` alert
