# ADR-0005: Two paths for CloudTrail: a fast queue and a locked archive

- **Status:** Accepted
- **Date:** 2026-12-09

## Context

Detections should fire within about a minute of an attack. CloudTrail's delivery to S3 runs roughly five minutes behind, which is too slow for live detection but is the durable, verifiable record. The archive also needs to resist tampering: an attacker who gains access often tries to erase their tracks.

## Decision

**Archive path.** One multi-region trail, management events only (read and write), with log file validation, writes to an S3 bucket that has:

- Object Lock in **governance** mode with 30-day default retention, never compliance mode (compliance-mode objects cannot be deleted by anyone, including the account owner, until retention ends);
- lifecycle expiry after 30 days, plus cleanup of noncurrent versions and delete markers;
- SSE-KMS with a customer-managed key whose policy only lets CloudTrail encrypt for this trail;
- a bucket policy that only lets this trail write, and denies non-TLS access.

**Hot path.** An EventBridge rule on the default bus sends every CloudTrail management event and console sign-in to an SQS queue (SSE, 4-day retention, dead-letter queue). The rule state is `ENABLED_WITH_ALL_CLOUDTRAIL_MANAGEMENT_EVENTS`, which adds read-only events such as `GetSecretValue`; plain `ENABLED` delivers write events only. The region is `us-east-1`, where global-service events (IAM, STS) are delivered, so one rule covers both.

Data events (S3 object reads, Lambda invocations) are off on both paths: high volume, billed per event.

## Alternatives considered

- **Archive only:** about 5 minutes behind, so not live.
- **Hot path only:** no durable, tamper-resistant record and nothing to backtest against.
- **CloudTrail to CloudWatch Logs:** adds per-GB ingestion cost and is no faster than EventBridge.

## Consequences

- Read-only events are far noisier than write events (for example `DescribeKey`, `GetRole`). EventBridge delivery is free; the volume mainly lands on SQS (well within the free tier at lab scale) and on ClickHouse storage.
- Governance mode can be bypassed by a principal with `s3:BypassGovernanceRetention`. The archive is tamper-*resistant*, not tamper-proof; the threat model says so.
- The archive bucket cannot be emptied early, so it lives in the long-lived foundation stack (ADR-0003).
- Some events do not follow the Get/List/Describe naming convention, so rules must use the `readOnly` field rather than event names to tell reads from writes.
