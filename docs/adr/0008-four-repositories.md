# ADR-0008: Four repositories, named `asoc-*`

- **Status:** Accepted
- **Date:** 2026-12-09
- **Supersedes:** ADR-0001

## Context

ADR-0001 split the project into three repositories by trust level. The first, `secops-cluster`, held both the AWS infrastructure and everything that runs on the cluster. Those two halves differ in the ways ADR-0001 cares about:

- **Credentials.** Terraform CI holds an AWS role that can change almost anything in the account. Cluster manifests need no cloud credentials at all: Flux pulls them from inside the cluster.
- **Pace.** Infrastructure changes rarely, and each one needs a careful plan review. Cluster changes (apps, policies, agent prompts) arrive weekly, mostly as Renovate digest bumps.
- **Blast radius.** A bad merge in the cluster repo should not be able to touch AWS, and the reverse.

ADR-0006 also named every AWS resource `asoc-*`, while the repositories were still `secops-*`.

## Decision

Four repositories under one prefix:

| Repository | Holds | Cloud credentials in CI |
|---|---|---|
| `asoc-infra` | Terraform and its CI/CD, node access scripts, and the project-wide docs (README, ADRs, progress, architecture, cost, threat model) | AWS, through OIDC (ADR-0007) |
| `asoc-cluster` | Everything Flux applies: Flux itself, namespaces, NetworkPolicies, workloads, kagent agents and their prompts, SOPS-encrypted secrets | None |
| `asoc-detections` | Detection rules, fixtures and rule CI; the only repository the detection-engineer agent can write to | None |
| `asoc-platform` | Application code (detection SDK, rule-runner, MCP servers, Slack bridge), evals, container image builds, ClickHouse migrations | Registry push only |

The rest of ADR-0001 stands, with `asoc-cluster` taking the place of `secops-cluster` for deployment:

- Images built in `asoc-platform` are referenced from `asoc-cluster` by digest.
- Agent prompts live in `asoc-cluster`, beside the agent definitions; `asoc-platform` provides the eval harness as a reusable workflow.

`secops-cluster` was renamed to `asoc-infra`, which keeps its history, rules, secrets and environment. GitHub redirects the old URL. `asoc-cluster` starts fresh, because nothing cluster-related had been built yet. `asoc-detections` and `asoc-platform` are created when their first content is ready, not as empty placeholders.

ADRs stay in one place, `asoc-infra`, so the project's decisions read as one numbered history.

## Alternatives considered

- **Keep three repositories:** the cluster's GitOps source would share a repository, and its review flow, with the AWS admin role.
- **A separate docs repository:** a fifth place to look, and docs would drift from the infrastructure they describe.
- **Keep `secops-*` names:** inconsistent with the resource names, and too generic to recognise as this project.

## Consequences

- `asoc-cluster` CI runs with no secrets and no cloud access; its required checks are lint and manifest validation.
- The CI roles trust the repository by numeric ID, not by name (ADR-0007), so the rename did not touch AWS access.
- The node's first boot installs Flux from `asoc-cluster` (ADR-0009). A change that needs both repositories, such as a new AWS role for a workload, ships as two PRs: infrastructure first, then the workload.
