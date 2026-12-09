# Progress

Scope of this repo (`secops-cluster`): Terraform, Flux manifests, kagent agent definitions and prompts, NetworkPolicies, SOPS config. Application code (SDK, rule-runner, MCP servers, Slack bridge, evals) lives in `secops-platform`; rules live in `secops-detections`. Images are referenced here by digest.

Status legend: `[ ]` not started, `[~]` in progress, `[x]` done, `[-]` cut (with a decision-log entry).

---

## Phase 0: Repo scaffolding

- [x] `LICENSE` (MIT, Sean McNally)
- [x] `.github/SECURITY.md` ("this is a lab"; how to report issues)
- [x] `README.md` skeleton (purpose, three-repo map, status)
- [x] `.gitignore` (Terraform state and plans, `.terraform/`, `*.tfvars` except `*.tfvars.example`, kubeconfigs, age keys, decrypted secrets, `docs/HANDOFF.md`) and `.gitattributes` (LF line endings)
- [x] `.editorconfig`
- [x] `.gitleaks.toml` (default rules plus two AWS account ID rules, example IDs allowlisted; regexes tested locally)
- [x] `.pre-commit-config.yaml` (gitleaks, `terraform fmt`, tflint, shellcheck, yamllint, whitespace/EOF hygiene)
- [-] `.sops.yaml`: moved to Phase 2 (see decision log)
- [x] `.github/workflows/ci.yml` (gitleaks over full history, actionlint, yamllint, shellcheck, terraform fmt, tflint, trivy config; no cloud credentials). `terraform validate` per stack is added in Phase 1.
- [x] CI self-test: `.github/scripts/gitleaks-selftest.sh` plants a fake key and a non-example account ID in a temp dir and expects both flagged, and an example ID to pass
- [x] `.github/renovate.json` (pre-commit hooks, CI tool versions via annotations, GitHub Actions pinned to digests, Docker digests; Terraform providers picked up automatically)
- [x] `scripts/doctor.sh` (reports missing tools and versions, incl. the AWS Session Manager plugin; installs nothing)
- [x] `docs/adr/` with ADR template, ADR-0001 (three-repo split), ADR-0002 (single AWS account)
- [x] `docs/architecture.md` and `docs/cost.md` stubs
- [x] Branch pushed, PR #1 opened and merged (2026-12-09)
- [x] Renovate GitHub App installed on this repo (Owner)
- [x] Local pre-commit moved to Python 3.12 via uv; all hooks pass (see decision log)
- [x] **Accept:** CI green on the scaffolded repo (2026-12-09: secret scan over 9 commits clean; self-test flagged the fake key and the non-example account ID and passed the example ID; all lint steps pass)
- [x] **Accept:** pre-commit blocks a planted fake key (2026-12-09: on a throwaway branch, the gitleaks hook flagged a generated `AKIA...` key and the commit exited 1; branch and file deleted)

## Phase 1: AWS foundation (Terraform, single account, us-east-1)

### Verify before building (record version + source link in the decision log)
- [ ] Terraform and AWS provider versions to pin; S3 backend native locking (`use_lockfile`)
- [ ] CloudTrail delivery to an S3 bucket with Object Lock default retention
- [ ] Object Lock governance + versioning + lifecycle interaction (current and noncurrent expiry, delete markers)
- [ ] EventBridge: CloudTrail-sourced events require an enabled trail; us-east-1 receives global-service (IAM/STS) events; exact rule state for read-only management events; event-pattern syntax for `aws.` sources
- [ ] EventBridge to SQS: queue policy with `aws:SourceArn`; SSE-SQS; target DLQ vs queue redrive DLQ
- [ ] Vector `aws_sqs` source: assume-role from the EC2 instance profile
- [ ] Pod access to IMDSv2 (hop limit) and blocking it with NetworkPolicy (`ipBlock.except`) on k3s
- [ ] k3s: current stable release to pin; embedded NetworkPolicy controller; local-path data across instance stop/start
- [ ] SSM Session Manager: agent on the chosen AMI, port forwarding to the k3s API, safe kubeconfig delivery
- [ ] EC2: burstable credit-mode default, AMI lookup, current instance/EBS/public IPv4 prices
- [ ] AWS Budgets + SNS email

### Build
- [ ] `infra/terraform/bootstrap` (state bucket: versioning, encryption, public access block)
- [ ] `infra/terraform/modules/archive-bucket` (versioning, Object Lock governance 30d, lifecycle incl. noncurrent expiry, public access block, SSE, CloudTrail bucket policy)
- [ ] `infra/terraform/modules/cloudtrail` (multi-region management-event trail, log file validation)
- [ ] `infra/terraform/modules/budget` ($50 budget, SNS topic, email subscription)
- [ ] `infra/terraform/modules/network` (VPC, one public subnet, IGW, route table, zero-ingress security group)
- [ ] `infra/terraform/modules/k3s-node` (EC2, IMDSv2, encrypted gp3 root, instance role and profile, user-data template)
- [ ] `infra/terraform/modules/ingest-queue` (EventBridge rule incl. read-only events, SQS queue + DLQ, queue policy)
- [ ] `infra/terraform/modules/ingest-reader-role` (role assumed by the node role; receive/delete/get-attributes on the one queue)
- [ ] Root stacks `foundation` and `lab` + `terraform.tfvars.example` for each
- [ ] `scripts/up.sh` / `scripts/down.sh` (start/stop the node)
- [ ] `scripts/kubeconfig.sh` (SSM port forward to the k3s API; kubeconfig delivered without leaving it in SSM command history)
- [ ] `scripts/verify-ingest.sh` (create and delete a throwaway IAM user; time until it appears in SQS)
- [ ] CI: tflint + trivy config clean for all stacks
- [ ] ADRs: single account; hot path vs archive; Object Lock governance; state backend; node access and IMDS
- [ ] `docs/cost.md` estimate (running vs stopped)

### Gates (Owner approval required)
- [ ] Each stack's `terraform plan` shown and approved before its apply

### Acceptance
- [ ] `terraform plan` clean for all stacks
- [ ] Manual `aws iam create-user` appears in SQS within about 2 minutes (measured latency recorded)
- [ ] `kubectl get nodes` works from the Owner's machine with no inbound ports open
- [ ] Budget alarm exists
- [ ] `docs/cost.md` written

---

## Open questions

None at the moment.

---

## Decision log

| Date | Decision | Reason | Source / ADR |
|---|---|---|---|
| 2026-12-08 | Three repos: `secops-cluster` (infrastructure and deployment), `secops-detections` (rules, fixtures, rule CI), `secops-platform` (SDK, runner, MCP servers, bridge, evals, image builds). Images are referenced here by digest. | Owner decision; keeps each repo's write scope and CI narrow. | Owner; ADR-0001 to follow |
| 2026-12-08 | Planning session only: no AWS, GitHub or install commands run. | Owner decision; build slowly with review between phases. | Owner |
| 2026-12-08 | Single AWS account instead of separate platform and victim accounts. | Owner decision; simpler access and billing. Trade-off: attack simulations run beside the platform, so guard rails (open question 5) and the threat model must cover it. Side benefit: the trail also records the platform's own API calls, so "detect my own agents" works without a second trail. | Owner; ADR-0002 to follow |
| 2026-12-08 | Region `us-east-1`. One EventBridge rule there receives both regional and global-service (IAM/STS) events. The trail stays multi-region for the archive. | Owner decision. | Owner |
| 2026-12-08 | Read-only management events are delivered on the hot path, not just write events. | Credential-access and recon techniques (e.g. reading secrets or SSM parameters) are read-only calls and would otherwise only reach the 5-minute archive. | Owner |
| 2026-12-08 | Terraform state in S3 with versioning and native locking. | Owner decision; state survives laptop loss and supports teardown/rebuild. | Owner; ADR to follow |
| 2026-12-08 | Archive keeps 30-day Object Lock governance retention; a teardown leaves the archive bucket in place (it must live outside the destroyable stack). | Owner decision (option c). | Owner |
| 2026-12-08 | Pods reach IMDS (hop limit 2), but NetworkPolicy blocks IMDS in every namespace except Vector's, and the node role can do little beyond assuming the ingest role. | Owner approved; keeps sandboxed LLM-authored code away from AWS credentials. | Owner; ADR to follow |
| 2026-12-08 | AWS budget of $50 on the single account. | Owner decision. | Owner |
| 2026-12-08 | License: MIT. | Owner decision. | Owner |
| 2026-12-08 | GuardDuty not used. | Owner decision; it is a paid managed service and not part of the core pipeline. | Owner |
| 2026-12-08 | Repos live under the `seanmcnally256` GitHub account: `secops-cluster`, `secops-detections`, `secops-platform`. LICENSE holder: Sean McNally. | Owner decision. | Owner |
| 2026-12-08 | Terraform split into three root stacks: `bootstrap` (state bucket), `foundation` (long-lived: archive bucket, trail, budget), `lab` (destroyable: network, node, ingest). | An Object Lock bucket cannot be destroyed while it holds locked logs, so it must sit outside the stack that gets torn down; logging also keeps running while the node is gone. | Owner approved; ADR to follow |
| 2026-12-08 | Node access via SSM Session Manager (shell and port forwarding to the k3s API); no Tailscale, no jump box, zero inbound ports. | No extra machine or third-party account, no extra secret, and every session is logged in CloudTrail. | Owner approved; ADR to follow |
| 2026-12-08 | Node instance type `t3a.xlarge` (4 vCPU, 16 GB, amd64) with unlimited CPU credits and an alarm on surplus-credit charges. | Burstable fits a mostly idle lab; unlimited avoids throttling mid-demo; the alarm catches cost drift. Prices to be confirmed in `docs/cost.md`. | Owner approved |
| 2026-12-08 | Cross-repo ownership: agent prompts stay in `secops-cluster`, and `secops-platform` exposes the eval harness as a reusable workflow that this repo calls when prompts change; `secops-platform` owns the ClickHouse schema and migrations and ships them as an image pinned here by digest; `secops-cluster` is the front-door repo (README, architecture, threat model, cost, demo script). | One source of truth for the schema; prompts stay beside the agent definitions they configure; one place for a reader to start. | Owner approved |
| 2026-12-08 | No AI attribution in commits, PRs or docs. | Handoff doc ground rule 7. | Handoff doc section 0 |
| 2026-12-08 | Attack simulations run under a dedicated attacker role with an explicit deny on platform-tagged resources, the archive trail and bucket, and the state bucket. | Limits accidental damage from simulations in the shared account. Residual risk: principals the simulations create are not bound by the deny. | Owner approved; ADR-0002 |
| 2026-12-08 | The handoff/planning document stays out of git (`.gitignore`). | It contains personal context not meant for a public repo; the decisions it drives are recorded here and in ADRs. | Owner |
| 2026-12-08 | `.sops.yaml` moved from Phase 0 to Phase 2. | It needs the real age public key; a placeholder would be a broken config sitting in the repo. | — |
| 2026-12-08 | Tool versions pinned in Phase 0: Terraform 1.14.8 (matches the Owner's local install), gitleaks v8.21.2, trivy 0.57.1, actionlint 1.7.4, yamllint 1.35.1, tflint v0.54.0, pre-commit-hooks v5.0.0, shellcheck-py v0.10.0.1, pre-commit-terraform v1.96.2, actions/checkout v4, setup-terraform v3, setup-tflint v4. | Except Terraform, these are known-good releases chosen from memory, without checking upstream (no GitHub access this session). They are likely behind current; Renovate raises them and pins actions to commit digests once installed. The first CI run confirms they resolve. | To verify on first CI run |
| 2026-12-09 | PR #1 (Phase 0) merged by the coding agent. | One-off: the Owner explicitly approved this merge. The default stays: the Owner merges. | Owner |
| 2026-12-09 | Local pre-commit runs on the Owner's Python 3.8.5 (pre-commit 3.5.0), but the shellcheck hook cannot install: Python 3.8.5 (OpenSSL 1.1.1g) fails TLS verification for `github.com`. Hooks fail closed until fixed; `SKIP=shellcheck` was used only for the acceptance test commit. CI is unaffected. | Fix: a current Python for local tooling (3.12 is needed for `secops-platform` anyway). | Owner to decide |
| 2026-12-09 | Local pre-commit now runs from uv (`uv tool install pre-commit --python 3.12`, pre-commit 4.7.0); the Python 3.8 copy was removed. `pre-commit run --all-files` passes, shellcheck included. | Resolves the TLS failure above without touching the system Python. | Owner approved |
