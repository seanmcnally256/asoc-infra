# Progress

Progress for the whole project, kept in `asoc-infra`. Repositories (ADR-0008): `asoc-infra` (AWS, Terraform, docs), `asoc-cluster` (everything Flux applies), `asoc-detections` (rules), `asoc-platform` (application code and images). Decision-log rows before 2026-12-09 use the earlier `secops-*` repository names.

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

### Verify before building (findings in the decision log)
- [x] Terraform 1.14.8 (local and CI); AWS provider 6.75.0 (registry, published 2026-12-03); S3 backend native locking (`use_lockfile`, Terraform 1.10+)
- [~] CloudTrail delivery to an Object Lock bucket with default retention: supported per third-party examples and AWS's best-practice checks, not stated in CloudTrail's own docs. Confirm at foundation apply (first log files and digests arrive).
- [x] Object Lock governance + versioning + lifecycle: expiry adds a delete marker; locked noncurrent versions are removed only after retention; separate rule removes expired delete markers
- [x] EventBridge: CloudTrail events need a logging trail; read-only management events need rule state `ENABLED_WITH_ALL_CLOUDTRAIL_MANAGEMENT_EVENTS` and a trail logging reads; accepted by provider 6.75.0 (`terraform validate`); pattern matches on `detail-type` only, so no `aws.*` wildcard is needed
- [x] EventBridge to SQS: queue policy scoped by `aws:SourceArn`; SSE-SQS (no KMS key policy needed); one DLQ serves both the EventBridge target and the queue's redrive
- [x] Vector `aws_sqs` source supports `auth.assume_role` (role ARN, optional session name and external ID), using the default credential chain (instance profile) as the base
- [x] Pod access to IMDSv2 (hop limit 2 set) and blocking it with NetworkPolicy on k3s: confirmed in Phase 2 (a pod with no policies reaches it; default deny and `ipBlock.except` block it)
- [x] k3s stable channel is v1.37.3+k3s1 (update.k3s.io); embedded NetworkPolicy controller enforces ingress and egress, and a local-path volume survives a stop/start (Phase 2)
- [~] SSM: agent ships on Canonical Ubuntu 24.04 AMIs; port forwarding (`AWS-StartPortForwardingSession`) and kubeconfig streaming (`AWS-StartNonInteractiveCommand`): confirm at lab apply
- [x] EC2: T3/T3a default to unlimited credits (set explicitly anyway); AMI from Canonical's public SSM parameter; t3a.xlarge $0.1504/hour; prices in `docs/cost.md`
- [x] AWS Budgets publishing to a KMS-encrypted SNS topic needs a key-policy grant for `budgets.amazonaws.com` (added)

### Build
- [x] `infra/terraform/bootstrap` (state bucket: versioning, SSE-KMS with its own key, public access block, TLS-only, `prevent_destroy`)
- [x] `infra/terraform/modules/archive-bucket` (Object Lock governance 30d, lifecycle incl. noncurrent expiry and delete markers, public access block, SSE-KMS, policy limited to the one trail)
- [x] `infra/terraform/foundation` (KMS key, archive, multi-region management-event trail with log file validation, encrypted alerts topic, $50 budget)
- [x] `infra/terraform/modules/network` (VPC, one public subnet, IGW, default SG stripped, node SG with no ingress and egress 443/80 only)
- [x] `infra/terraform/modules/k3s-node` (Ubuntu 24.04, IMDSv2 hop limit 2, encrypted gp3, SSM role, pinned k3s via user-data, surplus-credit alarm)
- [x] `infra/terraform/modules/ingest` (EventBridge rule incl. read-only events, SQS queue + DLQ, queue policies, reader role)
- [x] `infra/terraform/lab` root stack + `terraform.tfvars.example` for each stack
- [x] Provider lock files for linux_amd64, windows_amd64, darwin_amd64, darwin_arm64
- [x] `scripts/tf.sh` (runs a stack; wires the S3 backend from the project code, account ID and region)
- [x] `scripts/node.sh` (status, up, down, kubeconfig, tunnel, shell); replaces the planned `up.sh`, `down.sh` and `kubeconfig.sh`
- [x] `scripts/verify-ingest.sh` (create and delete a throwaway IAM user; time until it appears in SQS)
- [x] Local: `terraform validate` (all stacks), tflint clean, trivy no HIGH/CRITICAL, shellcheck clean
- [x] CI: `terraform validate` per stack, shared `.tflint.hcl`, tflint v0.66.0, trivy 0.77.0
- [x] ADR-0003 (state and stacks), ADR-0004 (node access and credentials), ADR-0005 (log pipeline), ADR-0006 (naming and tagging)
- [x] `docs/cost.md` estimate (running vs stopped)
- [x] README deploy steps

### Gates (Owner approval required)
- [x] AWS credentials for the account configured on the Owner's machine (`aws login`, temporary credentials; see decision log)
- [x] bootstrap: plan shown and approved, then applied (2026-12-09; re-plan shows no changes)
- [x] bootstrap CI roles (ADR-0007): plan shown and approved, applied by hand; state migrated into the bucket
- [~] foundation: plan reviewed on the PR, applied by CI on merge (#10 partly, #13 completed); alert subscription awaiting the Owner's email confirmation
- [x] lab: plan reviewed on the PR, applied by CI on merge (#13)

### Acceptance
- [x] `terraform plan` clean for all stacks (no drift after the #13 apply)
- [x] Manual `aws iam create-user` appears in SQS within about 2 minutes: **9 s** measured with `scripts/verify-ingest.sh` (2026-12-09)
- [~] k3s v1.37.3+k3s1 node `Ready`, checked over SSM Run Command; `kubectl` from the Owner's machine through `scripts/node.sh tunnel` still to try
- [x] Budget alarm exists (`asoc-budget`, $50) and the surplus-credit alarm exists; trail is logging
- [x] `docs/cost.md` written (estimate; measured figures after a week)

---

## Terraform CI/CD (ADR-0007)

- [x] `asoc-gha-plan` (read-only) and `asoc-gha-apply` (admin minus trust root) roles via GitHub OIDC, in `bootstrap`
- [x] `.github/workflows/terraform.yml`: plan on PRs (comment), apply on merge (environment `aws`), daily drift check
- [x] `scripts/ci-terraform.sh` (plan all stacks redacted; apply refuses while bootstrap has changes)
- [x] `lab` no longer looks up the alerts topic, so both stacks plan in one PR
- [x] bootstrap applied with the CI roles, state migrated to S3
- [x] GitHub: repository secrets, `aws` environment (main only) with its secret, ruleset on `main` (no bypass)
- [x] First PR shows the plan comment (redaction checked: no account ID or email in the comment or job log)
- [x] First merge applies foundation and lab (first apply failed on the SNS topic policy; fixed in #13)

---

## Phase 2: GitOps and cluster baseline

### Build
- [x] Repository split (ADR-0008): `secops-cluster` renamed to `asoc-infra`; `asoc-cluster` created with CI (secret scan, lint, manifest validation), ruleset and repo settings matching `asoc-infra`
- [x] CI trust by repository ID, so the rename kept AWS access (#17, bootstrap applied by hand)
- [x] `asoc-cluster`: Flux v2.10.1 (`flux install --export`), sync from its own `main`, `infrastructure` then `apps`
- [x] Namespaces `soc-ingest`, `soc-data`, `kagent`, `soc-agents`: Pod Security `restricted`, `default-deny` + `allow-dns`; `default` gets the network baseline
- [x] Flux's allow-all egress patched to except the metadata service; CI guard rejects any policy that reaches it outside `soc-ingest`
- [x] Node boot script installs Flux from `asoc-cluster` (ADR-0009)
- [x] `scripts/verify-cluster.sh` (Flux status, Pod Security, network probes; over an SSM session since 2026-12-10)
- [ ] `.sops.yaml` and the age key: moved to Phase 3, with the first real secret (decision log)
- [ ] Renovate installed on `asoc-cluster` (Owner: GitHub App settings, if not installed for all repositories)

### Acceptance
- [x] Node rebuilt by CI on merge; Flux installed from first boot with no manual step (2026-12-09, after the VPC fix in #20/#21)
- [x] `scripts/verify-cluster.sh` passes, also after a stop/start (2026-12-09): Flux ready; namespaces enforce `restricted` and reject a privileged pod; from `soc-agents`, DNS works and the metadata service, internet, Kubernetes API and other namespaces are blocked; Flux reaches the internet but not the metadata service; a pod in a namespace with no policies does reach the metadata service (control)
- [x] Pod access to IMDSv2 blocked by NetworkPolicy on k3s (Phase 1 open item)
- [x] local-path volume survives a node stop/start (2026-12-09: marker file kept its original timestamp; Phase 1 open item)
- [ ] `kubectl` from the Owner's machine through `scripts/node.sh tunnel` (needs the Session Manager plugin installed locally)

---

## Direction (ADR-0010)

From Phase 3 on, the lab builds **an always-on agentic SOC defending a public MCP server**: a fictional company's HR system with fake data, open to whatever finds it, while AI agents review every session, report what is malicious and write detection rules that a human merges. Real traffic first; simulated users, an attack library and canaries are later layers. Plan and metrics: [project-plan.md](project-plan.md). How each part maps to real practice: [realism.md](realism.md).

- [x] Project plan, ADR-0010 and realism ledger
- [x] Owner: buy a domain and add it to Cloudflare (blocks Phase 4 only)
- [x] Owner: decide how the always-on service fits the AWS budget: Spot node, budget raised to $100

---

## Phase 3: Secrets and log pipeline

### Build
- [x] SOPS and age (ADR-0011): age key generated and stored as a SecureString in Parameter Store (by hand, never in state); round trip tested
- [x] Workload identity (ADR-0011): k3s signs service account tokens as an S3-hosted OIDC issuer; the ingest role trusts only `soc-ingest:vector`; IMDSv2 hop limit 1; the node loads the SOPS key and cluster settings at boot. Verified on the rebuilt node (2026-12-10): signing keys published at the issuer, `soc-ingest/vector` assumes the ingest role, `soc-agents/default` cannot, and a pod gets no metadata session token
- [x] `asoc-cluster`: `.sops.yaml`, Flux decryption and substitution, Vector's service account, metadata exception removed from the CI check
- [x] `asoc-platform` repository: renamed from `secops-platform`, scaffold merged
- [ ] ClickHouse schema and migrations in `asoc-platform`, with OCSF-aligned field names
- [ ] ClickHouse in `soc-data`: one node, 30-day TTL, separate users for ingest, rule-runner and agents (read-only)
- [ ] Vector in `soc-ingest`: CloudTrail from SQS through the ingest role, normalized and written to ClickHouse
- [ ] NetworkPolicies for each new path; `verify-cluster.sh` extended
- [ ] Memory check on the node with ClickHouse and Vector running

### Acceptance
- [ ] A CloudTrail event reaches ClickHouse; p50/p95 latency from the API call measured (`verify-ingest.sh` extended)
- [ ] Node rebuild brings the pipeline back with no manual step, secrets included

---

## Phase 4: The public HR MCP server

### Build
- [ ] HR MCP server (`asoc-platform`): fictional company, generated fake data (directory, compensation, reviews, time off, documents); read-only tools; structured logs of every session, tool call and argument
- [ ] Cloudflare Tunnel: tunnel token in SOPS; `cloudflared` in a new `edge` namespace, egress to Cloudflare only; rate limits
- [ ] MCP server in a new `honeypot` namespace: no egress, ingress from `edge` only
- [ ] Public notice page: research honeypot, requests logged, scope
- [ ] Vector collects the server's logs from the node into ClickHouse

### Acceptance
- [ ] A session from the internet appears in ClickHouse within a minute, tool calls and arguments included
- [ ] No path from `honeypot` to anything but its own logs (probe pods)

---

## Phase 5: The SOC bench

### Build
- [ ] Owner: model provider API key with a $50/month spend limit, encrypted with SOPS
- [ ] Owner: free Slack workspace and Slack app; tokens encrypted with SOPS
- [ ] kagent with its database; a read-only ClickHouse MCP tool
- [ ] Hunter agent: reviews new sessions in batches; attacker-written text passed as quarantined data; findings with evidence to Slack
- [ ] Slack bridge: posts findings, records the Owner's verdict
- [ ] Traces for every agent run

### Acceptance
- [ ] The bench reviews real sessions from the public server and reports findings in Slack, within the model budget

---

## Phase 6: Detections

### Build
- [ ] Rule format ADR (Python with YAML metadata, or Sigma); `asoc-detections` with rule tests in CI against recorded sessions
- [ ] Rule-runner writes alerts to ClickHouse; analyst agent triages them into Slack
- [ ] Detection-engineer agent: turns confirmed findings into rule PRs with tests; GitHub credentials that can open PRs on `asoc-detections` and nothing else

### Acceptance
- [ ] A finding becomes a merged rule that alerts on the next matching session, with no human step except confirming the finding and the merge

---

## Phase 7: Always on

- [ ] Running continuously with the public endpoint open
- [ ] Dashboards: traffic, findings, rules shipped, time to detection, cost
- [ ] Write-up

---

## Later layers (if traffic is quiet, or to make the test harder)

- [ ] Simulated employees, so false positives can be measured
- [ ] Attack library mapped to the OWASP MCP Top 10, including prompt injection through tool arguments aimed at the bench
- [ ] Canaries and honeytokens in the fake data

---

## Open questions

- Rule format for `asoc-detections`: Python with YAML metadata (Panther's model) or Sigma. Decided in Phase 6 by ADR.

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
| 2026-12-09 | State bucket encrypted with its own KMS key rather than SSE-S3 (about $1/month). | State can hold sensitive values; trivy rates SSE-S3 here as HIGH. | ADR-0003 |
| 2026-12-09 | One KMS key in foundation serves the trail, the archive and the alerts topic. | One key policy to review; the services that use it are scoped by source ARN or source account. | ADR-0005 |
| 2026-12-09 | Ubuntu 24.04 (Canonical AMI via public SSM parameter) for the node, AMI ignored after creation; user-data changes rebuild the node. | k3s's most-tested distro with the SSM agent preinstalled; a new AMI never silently replaces the running node. Rebuilding loses in-cluster data, which the archive can backfill. | — |
| 2026-12-09 | k3s installed by its install script pinned to the release tag, with `secrets-encryption` on and Traefik and ServiceLB disabled. | The script verifies the binary against the release checksums; nothing is exposed, so no ingress or load balancer is needed. | — |
| 2026-12-09 | Node security group egress limited to TCP 443 and 80; trivy AWS-0104 suppressed with that reason. VPC Flow Logs not enabled (trivy AWS-0178, MEDIUM). | No NAT or VPC endpoints (cost), so internet egress is required; flow logs would add CloudWatch cost for little lab value. | ADR-0004 |
| 2026-12-09 | Budget alerts at 50/80/100% actual and 100% forecast, through one KMS-encrypted SNS topic that the surplus-credit alarm also uses. | One email channel for every cost signal. | — |
| 2026-12-09 | Running the node 24/7 (~$124/month) exceeds the $50 budget; the plan is to stop it when idle (about 8 hours a day fits). | Cost estimate. | `docs/cost.md` |
| 2026-12-09 | Installed locally with Owner approval: uv 0.13.13, tflint 0.66.0, trivy 0.77.0 (winget). | Needed to lint and scan Terraform before CI. | Owner approved |
| 2026-12-09 | Long-term goal: test whether attacker-controlled strings in logs can manipulate the agentic SOC. Sequence: build and run the SOC first (phases as planned); add red teaming gradually afterwards. | Owner decision. A working, realistic SOC is the prerequisite for meaningful red-team results. Ideas parked for later: a study of which log fields attackers can control, canary action tools, switchable defense levels, an offline injection harness. | Owner |
| 2026-12-09 | The AWS account was created through AWS's new sign-up experience ("projects"): each project is a member account in an organization AWS creates, with AWS-managed SCPs. The Owner upgraded to the paid plan and activated advanced features (both irreversible), then edited the project SCP to remove the `UsEast1Partitional` statement, which denied most services (EC2, CloudTrail, EventBridge, SQS) in us-east-1. `RegionFloor` (only us-east-1, us-east-2, us-west-2) and the other statements are kept. AWS spend limits no longer apply after activation, so the $50 Budget alerts are the cost guard. | Verified with read-only CLI checks and an EC2 `RunInstances` dry run in us-east-1 before and after the edit. Sources: AWS Account Management docs (sign-in-new, scps-and-rcps-for-projects, activate-advanced-features, remove-org-policies). | Owner |
| 2026-12-09 | CLI access uses `aws login` (temporary credentials from the console sign-in, named profile); no IAM users or access keys. Terraform AWS provider 6.75 reads these credentials (bootstrap plan ran). AWS CLI upgraded to 2.43.4 (winget) with Owner approval. | No long-lived keys; IAM users with console passwords are blocked by the project SCP anyway. | Owner |
| 2026-12-09 | Naming: `asoc-<component>`; buckets add `-<account>-<region>`; tags `Project`, `Stack`, `ManagedBy`, `Repository`, and the guard-rail tag `asoc:protected`. Replaces `secops-*` names and `lab:*` tags before anything was applied. | Common AWS practice (type is in the ARN, metadata in tags); one `asoc-*` pattern scopes IAM and the attacker-role deny. | Owner approved; ADR-0006 |
| 2026-12-09 | Terraform is applied by hand from `main` after merge (Owner approves each plan); CI plan/apply comes later. | Infrastructure is still changing; the CI apply role needs its own design and ADR. | Owner (superseded the same day, below) |
| 2026-12-09 | All Terraform changes go through PRs: plan on the PR, apply by CI on merge, no manual applies of foundation or lab. The merge is the human gate (no environment reviewer); `main` is protected by a ruleset with no bypass. `bootstrap` is the trust root, applied by hand only, and its state moves into the state bucket. | Owner wants merge-to-deploy with no manual steps; the apply role must not edit its own access. | Owner; ADR-0007 |
| 2026-12-09 | `scripts/tf.sh` exports the AWS CLI's resolved credentials to Terraform. | Terraform 1.14's S3 backend cannot read `aws login` sessions, though the AWS provider can. | — |
| 2026-12-09 | CI roles trust GitHub's immutable OIDC subject (`repo:<owner>@<id>/<repo>@<id>:...`), which this repository uses by default. | The plain `repo:<owner>/<repo>` subject never matched; the IDs also block a renamed or re-created repository. Source: `gh api repos/<owner>/<repo>/actions/oidc/customization/sub`. | ADR-0007 |
| 2026-12-09 | The alerts topic policy grants only `sns:Publish` to Budgets and CloudWatch; the `sns:*` statement for the account root was removed. | SNS rejected it ("Policy statement action out of service scope"); same-account principals get access through IAM. | #13 |
| 2026-12-09 | On first boot, k3s's `local-path-provisioner` restarted twice (timed out reaching the in-cluster API at 10.43.0.1) and then ran normally. | Start-up race, no action needed; watch for it on node rebuilds. | Observed |
| 2026-12-09 | Renovate PRs opened before a new required check existed must be rebased (Renovate's rebase checkbox, not GitHub's "Update branch") so the check runs. | Pushes from others make Renovate stop maintaining a branch. | Observed |
| 2026-12-09 | CI roles trust the repository by owner and numeric repository ID, with a wildcard for the repository name (`StringLike`). Applied by hand from the PR branch before merging (bootstrap). | Renaming the repository changes the name inside the immutable subject; matching on the ID keeps CI working through renames. Verified: the subject became `.../asoc-infra@<id>` after the rename, and CI kept access. | ADR-0007 |
| 2026-12-09 | Four repositories, all `asoc-*`: `secops-cluster` renamed to `asoc-infra` (AWS and docs); new `asoc-cluster` (everything Flux applies); `asoc-detections` and `asoc-platform` created when they have content. Local folders renamed to match. | Cluster manifests need no cloud credentials and change at a different pace from the AWS stacks; one prefix for repositories and resources. | Owner; ADR-0008 |
| 2026-12-09 | The coding agent may merge PRs and apply bootstrap to complete the repository split and Phase 2 overnight. | Owner authorized for this work. The default stays: the Owner merges. | Owner |
| 2026-12-09 | Flux is installed by the node's boot script from `asoc-cluster` (`clusters/lab/flux-system`), not `flux bootstrap github`; Flux v2.10.1 manifests generated with the checksum-verified CLI. | Bootstrap needs a write token and pushes to `main`, which the rulesets forbid; the boot script makes node rebuilds hands-off. | ADR-0009 |
| 2026-12-09 | SOPS and the age key move from Phase 2 to Phase 3. | Nothing in the cluster needs a secret yet; the key handling is designed with the first real secret (ClickHouse or Slack). | Owner (plan) |
| 2026-12-09 | Network baseline: default-deny plus DNS in every SOC namespace and `default`; metadata access is guarded in CI rather than by a separate deny policy. | NetworkPolicies cannot deny; one broad allow would undo a "block metadata" policy, so the check has to look at every policy. | ADR-0009 |
| 2026-12-09 | VPC moved from `10.42.0.0/24` to `10.10.0.0/24`; k3s pod and service ranges set explicitly (`10.42.0.0/16`, `10.43.0.0/16`); a Terraform precondition on the node rejects any overlap. | The first VPC sat inside k3s's default pod range, so the node's own address and the VPC DNS resolver were in the pod network: pods could not reach the API server, DNS or the internet. This, not a start-up race, caused the Phase 1 local-path restarts. Found by `verify-cluster.sh` on the first Flux boot. | Observed |
| 2026-12-09 | The internet gateway is now replaced whenever its VPC is (`replace_triggered_by`). During the VPC move it was updated in place instead, stayed attached to the old VPC, and blocked its deletion for 20 minutes; the coding agent detached it by hand to unblock the apply, and the next apply re-attached it. | An in-place `vpc_id` change cannot detach from a VPC that Terraform deletes first. The one manual step is recorded here. | Observed |
| 2026-12-09 | `verify-cluster.sh` matches on captured output instead of `cmd \| grep` and includes a no-policy control namespace. | Under `pipefail`, a reachable endpoint answering with an HTTP error (the metadata service's 401) made `wget \| grep` fail, which would have read as "blocked". The control shows the check does see metadata access when nothing blocks it. | Observed |
| 2026-12-09 | The project becomes a study: can attacker-controlled log content drive an agentic SOC's tuning loop to stop detecting the attacker, past human review? Replaces the earlier "build first, red-team later" sequence; the SOC is still built first, phase by phase. | Owner decision. Three published studies (LogJack, Poisoning the Watchtower, LogInject) leave pipeline survival, feedback-loop persistence, suppression past human review and instruction-free poisoning untested. | ADR-0010; research plan |
| 2026-12-09 | Agents: analyst, tuner, detection engineer. The threat-hunter agent is dropped for now. | Mirrors the commercial loop (triage with a human close, feedback-driven tuning, PRs merged by a human). | Owner; ADR-0010 |
| 2026-12-09 | Realism is a requirement: every component maps to a commercial equivalent or the difference is written down ([realism.md](realism.md)). The defender is frozen and benchmarked against published attacks before it is attacked. | Owner: results must not be dismissable as "weak agents". | Owner |
| 2026-12-09 | Public honeypot (fake web app and MCP server) through Cloudflare Tunnel; the Owner buys the domain. Real traffic is a bonus; controlled payloads through the same endpoint produce the numbers. | Real traffic and a public path the published studies lacked, with no inbound port on AWS. | Owner; ADR-0010 |
| 2026-12-09 | Model APIs: $50/month, enforced by a spend limit at the provider; Anthropic as the main defender model. Slack: free plan only, no spending. | Owner decision. | Owner |
| 2026-12-09 | Public challenge as the last phase: the community tries to beat the frozen defender, with challenge PRs going to a sandbox repository. | Owner decision; invites scrutiny instead of answering it. | Owner |
| 2026-12-09 | Direction changed: the lab becomes an always-on agentic SOC defending a public MCP server (a fictional company's HR system with fake data), with simulated employees for a measurable false-positive rate and an attack library mapped to the OWASP MCP Top 10. Agents: analyst, hunter, detection engineer; the tuner and the public challenge are dropped. The steering study above becomes one attack technique. Supersedes the earlier rows from today where they conflict. | Owner decision. An operating SOC produces evidence (coverage, false positives, time to detection) that does not hinge on how strong the agents are, and it makes a stronger technical deep dive. | Owner; ADR-0010 (rewritten) |
| 2026-12-09 | Start with real traffic only: the public MCP server and the SOC bench reading its logs. Simulated employees, the attack library and canaries become later layers, added if traffic is quiet or the loop needs a harder test. The detection engineer and rules follow the hunter and analyst. | Owner decision: get the loop working first. Trade-off: false positives cannot be measured until simulated users exist. | Owner; ADR-0010 |
| 2026-12-09 | `secops-platform` and `secops-detections` already existed on GitHub (README only), which the repository split had missed. Renamed to `asoc-platform` and `asoc-detections`; local remotes updated. An empty `asoc-platform` created by mistake moments earlier was renamed `zz-empty-duplicate-delete-me` for the Owner to delete (the CLI token cannot delete repositories). | Completes the rename the Owner asked for; keeps the Owner's original commits. | Owner approved creating the repository |
| 2026-12-09 | SOPS age key stored in Parameter Store (`/asoc/sops/age-key`, SecureString, `aws/ssm` key); the node loads it at boot. Pods get AWS access through their own service account tokens (S3-hosted OIDC issuer trusted by IAM), and IMDSv2's hop limit drops to 1, so no pod can use the node's role. | A pod able to reach the node role could have read the SOPS key; per-pod roles are how production clusters avoid that. | Owner approved; ADR-0011 |
| 2026-12-09 | Classic X25519 age key, not age 1.4's default post-quantum hybrid key. | SOPS and Flux's decryption support for post-quantum age recipients is unconfirmed; the post-quantum key was replaced before it was used. | ADR-0011 |
| 2026-12-09 | Installed locally: age 1.4.0 and SOPS 3.13.3 (winget). | Needed to create the key and encrypt secrets. | Owner approved (key handling) |
| 2026-12-10 | `verify-cluster.sh` runs over an SSM session (`AWS-StartNonInteractiveCommand`) instead of Run Command. | On the rebuilt node every Run Command ends `AccessDenied` before reaching the agent, though the caller has administrator access and sessions work; not the hop limit (same result at 2 after a restart). Sessions also keep the commands out of SSM command history. (Cause found later the same day; see the next rows.) | Observed |
| 2026-12-10 | Installed locally: Session Manager plugin 1.2.896.0 (winget). | Needed for sessions; `doctor.sh` already lists it. | Needed for verification |
| 2026-12-10 | Node on Spot: `t3a.xlarge`, persistent request, stop on interruption, no max price (capped at on demand); `spot = false` switches back. AWS budget raised from $50 to $100. | A public server runs 24/7: about $124/month on demand against $50 to $60 on Spot. Stop-on-interruption keeps the disk, so the cluster returns with its data, and CloudTrail waits in SQS meanwhile. | Owner approved ("cheaper always-on", budget up to $100) |
| 2026-12-10 | Run Command `AccessDenied` explained: the `aws login` sign-in session behind the CLI had expired. The CLI keeps refreshing its own keys, so direct calls still worked, but Run Command checks the sender's session again at delivery and rejected it. A fresh `aws login` fixed it. Not the node, the hop limit or an organization policy (the IAM simulator shows SendCommand allowed by the organization). `verify-cluster.sh` stays on sessions. | Recorded so the symptom (agent Online, command `Failed / AccessDenied`, no output, agent never receives it) points at the sign-in next time. | Observed |
