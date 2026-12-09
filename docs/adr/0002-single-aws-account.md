# ADR-0002: Run the lab in a single AWS account

- **Status:** Accepted
- **Date:** 2026-12-08

## Context

The original design used two AWS accounts: a *victim* account where attack simulations run, and a *platform* account hosting the log archive and the cluster. Separate accounts are the standard way to stop an attack, real or simulated, from touching the system that is supposed to observe it.

For a one-person lab, a second account adds setup and access work (an Organization or cross-account roles, two sets of credentials, two budgets, cross-account bucket and queue policies) for a benefit that matters mostly at production scale.

## Decision

Run everything in one AWS account, in `us-east-1`.

To limit the damage simulations can do, run them under a dedicated **attacker role** with an explicit deny on:

- resources tagged as part of the platform,
- the archive CloudTrail trail and its S3 bucket,
- the Terraform state bucket.

## Alternatives considered

- **Two accounts, as originally planned:** stronger isolation, more moving parts and cost to run for a lab.
- **One account with no guard rails:** simplest, but a simulation that stops logging or deletes buckets could break the lab itself.

## Consequences

- **Simpler:** one set of credentials, one budget ($50), no cross-account trust. The ingest path is all within the account.
- **A bonus for detection:** the trail records the platform's own API calls too, so the lab can hunt its own agents' activity without a second trail.
- **Residual risk, stated honestly:** the guard rails protect against accidental damage from simulation tooling, not against a determined attacker. Some simulations create IAM users and attach administrator policies, and a principal created that way is not bound by the attacker role's deny. Production would use separate accounts with service control policies. This is recorded in the threat model.
- `us-east-1` is where AWS delivers events for global services (IAM, STS), so one EventBridge rule there covers both regional and global activity.
