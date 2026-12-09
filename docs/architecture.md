# Architecture

> Stub. Sections are filled in as each phase lands; measured numbers replace estimates.

## Overview

One AWS account in `us-east-1` (see [ADR-0002](adr/0002-single-aws-account.md)). CloudTrail records management events (read and write) and feeds two paths:

- **Hot path (live detection):** CloudTrail → EventBridge → SQS → Vector → ClickHouse. Target latency is about a minute; the measured p50/p95 goes here.
- **Archive (integrity, backfill, backtests):** CloudTrail → S3 with Object Lock in governance mode, 30-day retention. About 5 minutes behind.

A single EC2 node runs k3s, managed by Flux from this repo. Nothing on it is reachable from the internet; operator access is through AWS Systems Manager Session Manager.

## Terraform stacks

| Stack | Lifetime | Contents |
|---|---|---|
| `bootstrap` | permanent | Terraform state bucket |
| `foundation` | long-lived, survives teardown | archive bucket, CloudTrail trail, budget |
| `lab` | destroyable | network, k3s node, ingest queue, IAM roles |

## Cluster

TBD (Phase 2): namespaces, Flux Kustomizations, NetworkPolicy model.

## Data flow and trust boundaries

TBD (Phase 8, with the threat model).

## Measured latency

TBD (Phase 1 and Phase 3).
