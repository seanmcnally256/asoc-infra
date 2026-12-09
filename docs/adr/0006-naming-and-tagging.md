# ADR-0006: Name resources `asoc-<component>` and carry metadata in tags

- **Status:** Accepted
- **Date:** 2026-12-09

## Context

The first draft named everything `secops-*` and used `lab:*` tag keys. Before anything is created in AWS, the naming should follow common practice, because renaming later replaces resources, and some of them (the state bucket, the Object Lock archive) are protected or hard to replace.

Two conventions were weighed:

- **Azure CAF style:** a resource-type abbreviation first (`rg-`, `st-`), then workload, environment and region.
- **Common AWS practice:** a short workload prefix and a component name. The resource type is already part of every ARN and of each service's own namespace, so it is not repeated in the name. Metadata such as environment, owner and repository goes in tags, which cost reports and policies can use.

The project has one environment and one region, so an environment segment (`-lab`) and a region code in every name would add length without telling a reader anything.

## Decision

**Names:** `asoc-<component>`, where `asoc` (agentic SOC) is the project code (Terraform variable `project`).

- S3 buckets add the account ID and region: `asoc-<component>-<account>-<region>`. Bucket names are global across all AWS customers, so this avoids collisions with other customers and with anyone who registers a predictable name first (bucket squatting).
- Names do not include a resource-type prefix, an environment or a region code.

| Resource | Name |
|---|---|
| State bucket / key | `asoc-tfstate-<account>-<region>` / `alias/asoc-tfstate` |
| Archive bucket / key | `asoc-cloudtrail-<account>-<region>` / `alias/asoc-logs` |
| Trail | `asoc-trail` |
| Alerts topic / budget | `asoc-alerts` / `asoc-budget` |
| Node | `asoc-k3s-01` |
| Ingest queue / DLQ / rule / role | `asoc-events` / `asoc-events-dlq` / `asoc-cloudtrail-to-events` / `asoc-ingest-reader` |

**Tags** (provider `default_tags` in every stack):

| Key | Value |
|---|---|
| `Project` | `asoc` |
| `Stack` | `bootstrap`, `foundation` or `lab` |
| `ManagedBy` | `terraform` |
| `Repository` | `secops-cluster` |
| `asoc:protected` | `true` |

`asoc:protected` is the guard-rail tag: the future attacker role is denied any action on resources that carry it. It is namespaced so it reads as a policy control rather than a description.

The repository names (`secops-cluster`, `secops-detections`, `secops-platform`) do not change.

## Alternatives considered

- **Type prefixes (`s3-`, `role-`, Azure CAF style):** they repeat what the ARN and console already show. They also break single-pattern IAM scoping such as `role/asoc-*`.
- **`asoc-lab-<component>`:** there is only one environment, so `lab` would appear in every name without distinguishing anything.
- **A short region code (`use1`) in bucket names:** the full region name is what AWS itself uses in generated bucket names (for example CDK's bootstrap bucket), and it needs no lookup table.
- **Keeping `secops-*`:** the repository name is not the workload name, and `secops` is too generic to scope IAM patterns safely.

## Consequences

- One pattern (`asoc-*`) matches everything the project owns in IAM resource ARNs and in the attacker-role deny statements.
- Cost Explorer and Resource Groups can filter on `Project`, `Stack` and `Repository` without parsing names.
- A second environment would need an environment segment or a different `project` value. That is a rename, so decide it before building one.
- `scripts/tf.sh` derives the state bucket name from the account and region. Changing the region therefore means a new state bucket.
