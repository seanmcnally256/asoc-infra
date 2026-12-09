# ADR-0007: Terraform changes reach AWS only through pull requests

- **Status:** Accepted
- **Date:** 2026-12-09

## Context

Until now the Owner approved each plan and the coding agent applied it from a laptop. That leaves three gaps:

- what runs in AWS can drift from `main`;
- applies depend on one person's machine and session;
- nothing forces a change through review.

The Owner wants a merge to `main` to be the only way infrastructure changes, with no manual steps.

Constraints:

- **Human gates are core to the project.** No apply happens without a human decision.
- **The repository is public.** CI logs and PR comments are visible to anyone.
- **No long-lived cloud keys** in GitHub or anywhere else.
- **The CI credentials become part of what the red team will later attack.**

## Decision

**Flow**

| Event | Job | AWS role | What it does |
|---|---|---|---|
| Pull request | `terraform plan` (required check) | `asoc-gha-plan` | Plans `bootstrap`, `foundation` and `lab` without taking the state lock, then posts a redacted plan as a PR comment. |
| Push to `main` (a merge) | `terraform apply` in the `aws` environment | `asoc-gha-apply` | Stops if `bootstrap` has changes, then plans and applies `foundation`, then `lab`, each from a saved plan. |
| Daily schedule | `terraform plan` | `asoc-gha-plan` | Plans from `main` and fails if AWS has drifted from the code. A failed run emails the Owner. |

**The human gate is the merge.** The Owner reads the plan in the PR and merges. A ruleset on `main` enforces this:

- changes go through a pull request, and nobody can bypass that, admins included;
- the `secret scan`, `lint` and `terraform plan` checks must pass on a branch that is up to date with `main`;
- no force pushes or deletions.

The up-to-date rule means the plan the Owner read was made against the current `main`. Applies run one at a time, in merge order, and are never cancelled. A required reviewer can be added to the `aws` environment later if merge-to-apply proves too loose.

**Authentication** uses GitHub's OIDC provider in IAM, so there are no stored keys:

- **`asoc-gha-plan`** trusts `repo:<owner>@<owner-id>/*@<repo-id>:pull_request` and `…:ref:refs/heads/main`. GitHub issues these immutable subjects, which include numeric IDs. The owner and the repository ID are pinned and only the name is a wildcard, so renaming the repository keeps CI working, while a re-created repository with the same name cannot assume the roles. It has `ReadOnlyAccess`, plus read and decrypt on the state bucket.
- **`asoc-gha-apply`** trusts only `…:environment:aws`, and the repository restricts that environment to `main`. It has `AdministratorAccess` with explicit denies, which forbid it to:
  - change the CI roles or the OIDC provider;
  - change the state bucket's configuration, delete object versions, or write the bootstrap state;
  - change the state key;
  - touch Organizations or account settings.
- The role ARNs and the alert email are GitHub secrets. That keeps the account ID out of the repository, and GitHub masks secrets in logs. The CI script also redacts the account ID and the email from plan output.

**`bootstrap` is the trust root.** It holds the state bucket, its key, the OIDC provider and both CI roles. CI plans it on every PR and in the drift check, but never applies it: a change there needs a reviewed PR followed by a manual, Owner-approved apply. Its state moves from a local file into the state bucket (key `bootstrap/terraform.tfstate`), so CI can plan it and a lost laptop loses nothing. This amends ADR-0003.

The `lab` stack builds the alerts topic ARN from its name instead of looking the topic up, so a single PR can plan both stacks before `foundation` exists.

## Alternatives considered

- **Keep applying by hand:** it leaves the gaps above, and the Owner wants merge-to-deploy.
- **Required reviewer on the `aws` environment:** this would be a second click after the merge. The merge is already the review, so it's left as an option.
- **Terraform Cloud / HCP or Atlantis:** another service, account or server to run and secure, for one person's lab.
- **Least-privilege apply role (per-service actions):** this is the goal later. Until the stacks settle, it would fail on every new resource type. The denies protect the trust root in the meantime.
- **Letting CI apply `bootstrap` too:** the apply role could then rewrite its own permissions and trust policy.
- **Static access keys in GitHub secrets:** long-lived and leakable; OIDC removes them.

## Consequences

- No one, the agent included, applies `foundation` or `lab` by hand any more. Fixes go through a PR.
- Merging a PR that adds resources starts billing for them. For example, the first merge creates the node, which costs about $0.15 an hour while it runs.
- **What the apply role protects, and what it doesn't:**
  - Anything merged to `main` runs with near-administrator rights. The denies stop accidents and casual tampering, not a determined malicious change. Review is the control.
  - Pull-request plans run the PR's code with the read-only role. Only people with write access can open same-repo PRs; fork PRs get no OIDC token, so their plan check fails.
  - The read-only role can read most of the account, including the CloudTrail archive. That's a known exposure to revisit when the red-team phase starts.
- **When the drift check fails:** AWS was changed outside Terraform. Revert that change, or bring the code in line with it through a PR.
- **Bootstrap:** its changes stay rare, deliberate and manual. The apply job refuses to run while `bootstrap` has pending changes, so the two can't be applied out of step.
