# Security policy

## This is a lab

`secops-cluster` and its companion repos are a personal, open-source detection-and-response lab. They are built to demonstrate ideas, not to protect production systems. The lab deliberately runs attack simulations against its own AWS account. Do not deploy it into an account that holds anything you care about.

Known limitations, including the residual risks of running LLM agents over attacker-controlled log data, are documented in `docs/threat-model.md` once it exists. Nothing here should be read as a guarantee.

## Reporting a vulnerability

If you find a security issue in this code (for example, a way for log data to make an agent take an action outside its allowed tools, or a leaked credential), please report it privately through GitHub's "Report a vulnerability" button on the repository's Security tab rather than opening a public issue.

This is a one-person project, so responses are best effort.

## Scope

In scope: code and configuration in the `secops-cluster`, `secops-detections` and `secops-platform` repositories.

Out of scope: third-party components (k3s, Flux, kagent, ClickHouse, Vector, Phoenix and others). Report issues in those to their maintainers.
