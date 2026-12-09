# ADR-0001: Split the project into three repositories

- **Status:** Superseded by ADR-0008 (four repositories, renamed `asoc-*`)
- **Date:** 2026-12-08

## Context

The lab has three kinds of content that change for different reasons and need different levels of trust:

1. **Infrastructure and deployment:** Terraform, Flux manifests, agent definitions and prompts, NetworkPolicies. Changes here alter what runs and with which permissions.
2. **Application code:** the detection SDK, rule-runner, MCP servers, Slack bridge and eval harness, built into container images.
3. **Detection rules:** Python rules and their test fixtures. These are written partly by an LLM agent (detection-engineer), which opens pull requests for a human to review.

The detection-engineer agent needs write access to *something* in order to propose rules. Whatever it can write to should contain nothing else, so that a compromised or manipulated agent can, at worst, propose a bad rule for a human to reject.

## Decision

Use three repositories:

- `secops-cluster`: infrastructure and deployment (this repo), plus the project-wide docs (README, architecture, threat model, cost, demo script).
- `secops-detections`: rules, fixtures and rule CI. The detection bot's GitHub App is installed on this repo only, with branch protection requiring a human approval.
- `secops-platform`: application code, evals and image builds. Images are pushed to GHCR and referenced from `secops-cluster` by digest.

Cross-repo ownership:

- **Agent prompts** live in `secops-cluster`, beside the agent definitions they configure. `secops-platform` provides the eval harness as a reusable GitHub Actions workflow, which this repo calls when a prompt changes.
- **The ClickHouse schema and migrations** live in `secops-platform`, which ships them as a migrations image. `secops-cluster` runs that image (pinned by digest) as a Job. The eval harness, which builds throwaway databases from the same migrations, therefore never drifts from production.

## Alternatives considered

- **One repo:** simplest, but the bot would need write access to a repo containing the infrastructure and its own tool code. Path restrictions in the bot's code would be the only barrier.
- **Two repos (platform + detections):** bounds the bot just as well, but mixes slow-moving, high-privilege infrastructure with fast-moving application code in one CI and review flow.

## Consequences

- The bot's blast radius is the rules repo, enforced by GitHub permissions rather than by the bot's own code.
- Image digests make deployment reviewable: an application change reaches the cluster only via a pull request in this repo, typically opened by Renovate.
- Cost: changes that span repos need two pull requests in order (for example, a schema change ships in `secops-platform` first, then a digest bump here), and the eval secret has to be available to the calling repo.
