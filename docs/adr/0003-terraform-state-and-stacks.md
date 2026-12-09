# ADR-0003: Terraform state in S3, split into three stacks

- **Status:** Accepted (state location of `bootstrap` amended by ADR-0007)
- **Date:** 2026-12-09

## Context

The lab must be torn down and rebuilt from scratch to prove it is reproducible, and the node is expected to be destroyed and recreated often. Some resources must outlive that: the CloudTrail archive is under Object Lock and cannot be deleted while logs are locked, and logging should keep running while the node is gone. Terraform state also needs to survive the loss of a laptop and must not be committed to a public repo.

## Decision

Three root stacks under `infra/terraform/`:

| Stack | Lifetime | Contents | State |
|---|---|---|---|
| `bootstrap` | permanent | state bucket and its KMS key; CI roles (ADR-0007) | S3, in the bucket it creates (originally a local file; moved by ADR-0007) |
| `foundation` | long-lived, survives teardown | CloudTrail trail, locked archive bucket, KMS key, alerts topic, budget | S3 |
| `lab` | destroyable | network, k3s node, EventBridge rule, SQS queues, ingest role | S3 |

- The state bucket is versioned, encrypted with a dedicated KMS key, blocks public access and denies non-TLS requests. Locking uses Terraform's native S3 lock file (`use_lockfile`, Terraform 1.10+), so no DynamoDB table is needed.
- The bucket name is derived from the account ID (`asoc-tfstate-<account>-<region>`), so `scripts/tf.sh` can configure the backend from a fresh clone without reading the bootstrap stack's state.
- The `lab` stack finds foundation resources by name (the alerts topic) rather than reading foundation's state, so the two stacks share no state access.
- Provider versions are pinned with committed lock files covering Linux, Windows and macOS.

## Alternatives considered

- **Local state for everything:** simplest, but state is lost with the laptop.
- **One stack:** `terraform destroy` would fail on the locked archive bucket, and rebuilding the node would risk the logging configuration.
- **Bootstrap state migrated into its own bucket:** originally rejected as a two-step first run for one bucket. Adopted by ADR-0007 once the stack also held the CI roles and CI needed to plan it.

## Consequences

- A first deploy into a new account applies `bootstrap` with local state, then runs `scripts/tf.sh bootstrap init -migrate-state` to move it into the bucket.
- Order matters on first deploy: bootstrap, then foundation, then lab. Teardown is the reverse, and normally stops at `lab`.
- The state bucket has `prevent_destroy`; removing it is a deliberate code change.
