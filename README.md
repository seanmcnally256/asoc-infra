# asoc-infra

**Agentic SOC lab:** a public, reproducible AI detection-and-response lab on a single AWS account. Natural-language threat hunts become tested detection-as-code, the detections fire on live (simulated) attacks, and LLM agents triage the alerts. The agents are traced, evaluated against labelled ground truth, and threat-modelled. A human approves every merge, infrastructure change and remediation.

This repository holds the AWS infrastructure and the project-wide docs.

> **Status: under construction.** See [docs/PROGRESS.md](docs/PROGRESS.md) for what is built, what is next, and why each decision was made.

## How it fits together

```
 AWS account (us-east-1)                                  asoc-infra
 ───────────────────────
 Attack simulations (Stratus Red Team, under a guard-railed role)
 CloudTrail (management events, read + write)
   ├─► S3 archive (Object Lock, governance mode)       ~5 min, for backfill and backtests
   └─► EventBridge ─► SQS ─────────────────────────┐   ~1 min, for live detection
                                                   ▼
 EC2 node running k3s, managed by Flux                    asoc-cluster
   ├─ ClickHouse + Vector       log store and ingestion
   ├─ rule-runner               runs reviewed Python detections
   ├─ kagent + 3 agents         threat-hunter, detection-engineer, soc-analyst
   ├─ MCP servers               the agents' only tools (read-only, bounded)
   ├─ slack-bridge              the only component that talks to Slack
   └─ Phoenix                   traces of every agent run
```

## Repositories

| Repo | Holds |
|---|---|
| **asoc-infra** (this one) | Terraform and its CI/CD, node access scripts, and the project-wide docs |
| [asoc-cluster](https://github.com/seanmcnally256/asoc-cluster) | Everything Flux applies: namespaces, NetworkPolicies, workloads, kagent agents and prompts, encrypted secrets |
| asoc-detections *(planned)* | Detection rules, test fixtures, rule CI. The only repo the detection-engineer agent can open PRs against. |
| asoc-platform *(planned)* | Detection SDK, rule-runner, MCP servers, Slack bridge, evals, container image builds |

Why four: [ADR-0008](docs/adr/0008-four-repositories.md).

## Layout

```
infra/terraform/
  bootstrap/        trust root: state bucket, CI roles (applied by hand)
  foundation/       CloudTrail archive, alerts, budget
  lab/              network, k3s node, ingest queue
  modules/          building blocks for the stacks above
scripts/            tf.sh, node.sh, verify-*.sh, doctor.sh
  remote/           scripts that run on the node, sent over SSM
docs/               progress log, ADRs, architecture, cost
.github/            CI, Renovate config, security policy
```

## Getting started

```sh
scripts/doctor.sh      # reports which tools are missing; installs nothing
pre-commit install     # secret scanning and linting before every commit
```

## Deploy

Every change reaches AWS through a pull request ([ADR-0007](docs/adr/0007-terraform-ci-cd.md)):

1. Open a PR. The `terraform plan` check plans every stack and comments the plan on the PR.
2. Read the plan, then merge. Merging to `main` applies `foundation`, then `lab`.
3. A daily check fails if AWS has drifted from `main`.

`main` accepts changes only through pull requests with passing checks. Nobody applies `foundation` or `lab` by hand.

### First-time setup in a new account (once, by hand)

`bootstrap` is the trust root: the state bucket, its key, and the roles GitHub Actions uses. CI plans it but never applies it.

```sh
# With admin credentials for the account (for example `aws login`, then export AWS_PROFILE=...).
# Comment out `backend "s3" {}` in infra/terraform/bootstrap/versions.tf for this first apply only.
terraform -chdir=infra/terraform/bootstrap init
terraform -chdir=infra/terraform/bootstrap plan -out=tfplan    # review
terraform -chdir=infra/terraform/bootstrap apply tfplan
# Restore the backend block, then move the state into the new bucket:
scripts/tf.sh bootstrap init -migrate-state
```

Then, in the GitHub repository:

- **Secrets:**
  - `AWS_PLAN_ROLE_ARN` and `ALERT_EMAIL` as repository secrets.
  - `AWS_APPLY_ROLE_ARN` as a secret of an environment named `aws`, restricted to the `main` branch.
  - The role ARNs are bootstrap outputs (`scripts/tf.sh bootstrap output`).
- **Ruleset on `main`:**
  - require a pull request;
  - require the `secret scan`, `lint` and `terraform plan` checks, with the branch up to date;
  - block force pushes and deletion, with no bypass.

Later changes to `bootstrap` go through a PR as well, followed by a manual apply.

### After the first apply

```sh
scripts/verify-ingest.sh          # CloudTrail -> EventBridge -> SQS latency
scripts/verify-cluster.sh         # Flux in sync, network baseline holds
scripts/node.sh kubeconfig        # fetch the kubeconfig over SSM
scripts/node.sh tunnel            # in a second terminal
KUBECONFIG=~/.kube/asoc.yaml kubectl get nodes
```

Confirm the subscription email AWS sends to the alert address.

Day to day: run `scripts/node.sh down` when you stop working and `scripts/node.sh up` when you start. Stopping and starting the node is not a Terraform change. Running 24/7 costs more than the $50 budget ([docs/cost.md](docs/cost.md)). Teardown is a PR that removes the lab stack's resources. The foundation stack is meant to stay.

## Security

This is a lab that deliberately runs attack simulations. Don't deploy it into an AWS account that holds anything you care about. See [SECURITY.md](.github/SECURITY.md).

## License

[MIT](LICENSE)
