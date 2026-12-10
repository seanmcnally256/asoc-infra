# Architecture

> Stub. Sections are filled in as each phase lands; measured numbers replace estimates.

## Overview

One AWS account in `us-east-1` (see [ADR-0002](adr/0002-single-aws-account.md)). CloudTrail records management events (read and write) and feeds two paths:

- **Hot path (live detection):** CloudTrail → EventBridge → SQS → Vector → ClickHouse. Target latency is about a minute; the measured p50/p95 goes here.
- **Archive (integrity, backfill, backtests):** CloudTrail → S3 with Object Lock in governance mode, 30-day retention. About 5 minutes behind.

A single EC2 node runs k3s, managed by Flux from [asoc-cluster](https://github.com/seanmcnally256/asoc-cluster). Nothing on it is reachable from the internet; operator access is through AWS Systems Manager Session Manager.

## Terraform stacks

| Stack | Lifetime | Contents |
|---|---|---|
| `bootstrap` | permanent | Terraform state bucket and key, GitHub OIDC provider, CI roles |
| `foundation` | long-lived, survives teardown | archive bucket, CloudTrail trail, budget |
| `lab` | destroyable | network, k3s node, ingest queue, workload identity issuer, IAM roles |

## Cluster

The node's first boot installs k3s, then applies Flux from `asoc-cluster`. Flux then manages everything on the cluster, its own upgrades included ([ADR-0009](adr/0009-flux-from-first-boot.md)).

Flux applies `clusters/lab` in this order:

```
flux-system      Flux controllers + GitRepository (asoc-cluster, main, every 1 min)
infrastructure   namespaces and their network baseline       (wait: ready before apps)
apps             workloads                                    (dependsOn: infrastructure)
```

| Namespace | Runs | Reaches |
|---|---|---|
| `soc-ingest` | Vector | DNS; later SQS (with its own AWS role, ADR-0011) and ClickHouse |
| `soc-data` | ClickHouse | DNS; later, ingress from Vector, the rule-runner and the MCP servers |
| `kagent` | kagent controller | DNS; later, the Kubernetes API and the model provider |
| `soc-agents` | agents and MCP servers | DNS; later, only their own tools |
| `edge` *(Phase 4)* | cloudflared | DNS, Cloudflare's network, the honeypot |
| `honeypot` *(Phase 4)* | the public HR MCP server (fake data) | nothing: ingress from `edge` only, no egress |
| `flux-system` | Flux | everything except the metadata service |

**Network model.** Every SOC namespace, and `default`, starts with `default-deny` (all ingress and egress) plus `allow-dns`. NetworkPolicies only add permissions, so each workload ships the narrow allow policies it needs. A CI check in `asoc-cluster` rejects any policy that opens a path to the instance metadata service (`169.254.169.254`). The SOC namespaces also enforce the `restricted` Pod Security Standard.

**AWS access for pods** ([ADR-0011](adr/0011-secrets-and-workload-identity.md)). No pod can use the node's role: IMDSv2's hop limit of 1 drops the session token before it reaches a pod. A pod that needs AWS (Vector) assumes its own role with its service account token. The k3s API server signs those tokens as an OIDC issuer hosted in S3, which IAM trusts. Each role trusts exactly one service account.

**Secrets** are committed encrypted with SOPS. Flux decrypts them with an age key that the node copies from Parameter Store at first boot.

`scripts/verify-cluster.sh` checks all of this on the live cluster with probe pods.

## Data flow and trust boundaries

Everything a client sends the public MCP server is attacker-controlled: tool names, arguments, client name and version. It crosses a trust boundary at each hop, from Cloudflare to the server's log line, Vector, ClickHouse and the agents. The agents receive it as quarantined data, never as instructions ([project-plan.md](project-plan.md), [ADR-0010](adr/0010-agentic-soc-for-a-public-mcp-server.md)). Full diagram with Phase 5.

## Measured latency

TBD (Phase 1 and Phase 3).
