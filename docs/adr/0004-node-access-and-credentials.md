# ADR-0004: Reach the node through SSM; keep its AWS credentials narrow

- **Status:** Accepted; pod credentials amended by ADR-0011 (Vector gets its own role, IMDSv2 hop limit 1, no pod reaches the metadata service)
- **Date:** 2026-12-09

## Context

The cluster runs on one EC2 instance. Operators need `kubectl` and occasionally a shell. Nothing should be reachable from the internet. Inside the cluster, Vector needs AWS credentials to read the ingest queue, but most other pods, especially the sandbox Jobs that run LLM-written rule code, must have none.

## Decision

**Access.** AWS Systems Manager Session Manager, with no inbound security-group rules and no SSH keys. `scripts/node.sh` wraps it:

- `tunnel` forwards `localhost:6443` to the k3s API (the API certificate already covers `127.0.0.1`).
- `kubeconfig` streams `/etc/rancher/k3s/k3s.yaml` over a session (`AWS-StartNonInteractiveCommand`) instead of Run Command, so the admin credential is not stored in SSM command history.
- `shell` opens an interactive session.

**Credentials.** The node role has `AmazonSSMManagedInstanceCore` plus permission to assume one role, `asoc-ingest-reader`, which can only receive, delete and change visibility on the ingest queue. IMDSv2 is required with a hop limit of 2, which lets pods reach the metadata endpoint; Phase 2 adds a NetworkPolicy that blocks `169.254.169.254` for every namespace except Vector's.

## Alternatives considered

- **Tailscale:** works well, but adds a third-party account and an auth key that must be delivered to the node at boot.
- **A jump box:** still needs its own way in (SSH or SSM), costs money, needs patching, and puts an admin kubeconfig on a second machine.
- **IMDS hop limit 1:** blocks all pods from the metadata endpoint, so Vector would need long-lived access keys instead, which is worse.

## Consequences

- Operators need the AWS CLI and the Session Manager plugin, and credentials allowed to start sessions on the node.
- Every session is recorded in CloudTrail, which the lab itself ingests.
- Until the Phase 2 NetworkPolicy exists, any pod could use the node role. The role's reach (SSM plus reading one queue) limits the damage, and no workloads run before Phase 2.
- SSM and package installs need outbound 443 and 80 to the internet (no NAT gateway, no VPC endpoints, for cost). trivy's "unrestricted egress" finding is suppressed with that justification.
