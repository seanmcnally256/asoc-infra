# secops-cluster

A public, reproducible AI detection-and-response lab on a single AWS account. Natural-language threat hunts become tested detection-as-code, the detections fire on live (simulated) attacks, and LLM agents triage the alerts. The agents are traced, evaluated against labelled ground truth, and threat-modelled. A human approves every merge, infrastructure change and remediation.

> **Status: under construction.** Phase 0 (repo scaffolding) is in progress. See [docs/PROGRESS.md](docs/PROGRESS.md) for what is built, what is next, and why each decision was made.

## How it fits together

```
 AWS account (us-east-1)
 ───────────────────────
 Attack simulations (Stratus Red Team, under a guard-railed role)
 CloudTrail (management events, read + write)
   ├─► S3 archive (Object Lock, governance mode)       ~5 min, for backfill and backtests
   └─► EventBridge ─► SQS ─────────────────────────┐   ~1 min, for live detection
                                                   ▼
 EC2 node running k3s, managed by Flux from this repo
   ├─ ClickHouse + Vector       log store and ingestion
   ├─ rule-runner               runs reviewed Python detections
   ├─ kagent + 3 agents         threat-hunter, detection-engineer, soc-analyst
   ├─ MCP servers               the agents' only tools (read-only, bounded)
   ├─ slack-bridge              the only component that talks to Slack
   └─ Phoenix                   traces of every agent run
```

## The three repositories

| Repo | Holds |
|---|---|
| **secops-cluster** (this one) | Terraform, Flux manifests, kagent agent definitions and prompts, NetworkPolicies, SOPS config, and the project-wide docs |
| [secops-detections](https://github.com/seanmcnally256/secops-detections) | Detection rules, test fixtures, rule CI. The only repo the detection-engineer agent can open PRs against. |
| [secops-platform](https://github.com/seanmcnally256/secops-platform) | Detection SDK, rule-runner, MCP servers, Slack bridge, evals, container image builds |

Images built in `secops-platform` are referenced here by digest. Why three repos: [ADR-0001](docs/adr/0001-three-repo-split.md).

## Layout

```
.github/             CI workflows and helpers, Renovate config, security policy
docs/                progress log, ADRs, architecture, cost
scripts/             helper scripts (no manual one-off steps)
infra/terraform/     AWS infrastructure (Phase 1)
clusters/ infrastructure/ apps/   Flux and Kubernetes manifests (Phase 2+)
```

## Getting started

```sh
scripts/doctor.sh      # reports which tools are missing; installs nothing
pre-commit install     # secret scanning and linting before every commit
```

## Deploy the AWS foundation

Use credentials for the AWS account in your shell (for example `export AWS_PROFILE=...`). Every apply is reviewed first: run `plan`, read it, then apply the saved plan.

```sh
# 1. State bucket (once per account)
scripts/tf.sh bootstrap init
scripts/tf.sh bootstrap plan -out=tfplan && scripts/tf.sh bootstrap apply tfplan

# 2. Long-lived: CloudTrail, locked archive, alerts, budget
cp infra/terraform/foundation/terraform.tfvars.example infra/terraform/foundation/terraform.tfvars   # set alert_email
scripts/tf.sh foundation init
scripts/tf.sh foundation plan -out=tfplan && scripts/tf.sh foundation apply tfplan
#    Then confirm the subscription email AWS sends to alert_email.

# 3. Destroyable: network, k3s node, ingest queue
scripts/tf.sh lab init
scripts/tf.sh lab plan -out=tfplan && scripts/tf.sh lab apply tfplan

# 4. Check it
scripts/verify-ingest.sh          # CloudTrail -> EventBridge -> SQS latency
scripts/node.sh kubeconfig        # fetch the kubeconfig over SSM
scripts/node.sh tunnel            # in a second terminal
KUBECONFIG=~/.kube/secops.yaml kubectl get nodes
```

Day to day: `scripts/node.sh down` when you stop working and `scripts/node.sh up` when you start. Running 24/7 costs more than the $50 budget ([docs/cost.md](docs/cost.md)). Teardown is `scripts/tf.sh lab destroy`; the foundation stack is meant to stay.

## Security

This is a lab that deliberately runs attack simulations. Don't deploy it into an AWS account that holds anything you care about. See [SECURITY.md](.github/SECURITY.md).

## License

[MIT](LICENSE)
