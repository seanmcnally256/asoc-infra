# ADR-0010: An always-on agentic SOC defending a public MCP server

- **Status:** Accepted
- **Date:** 2026-12-09

## Context

The lab's foundation is in place: one AWS account, CloudTrail on a hot path, a k3s node managed by Flux, and a deny-by-default cluster. The project needs a purpose that uses that foundation, holds up to a technical deep dive, and matches what the market is building.

Two directions were weighed:

- A **study** of whether attacker-controlled log content can steer an agentic SOC into suppressing detections.
- An **operating SOC**: agents that watch a live, attacked service and write detection rules, each proven in CI before a human merges it.

The study's result would hinge on how strong the agents were, which invites the objection "you wrote weak agents". The operating SOC produces evidence that does not depend on that, such as coverage, false-positive rates and time to detection. It still contains the study's question, because the agents read attacker-written text.

MCP servers are a new and actively probed attack surface, with an OWASP Top 10 of their own, and few teams have detections for them.

## Decision

**Target.** A public MCP server posing as a fictional company's HR system, reached through Cloudflare Tunnel. All data is generated and fake, including canary records and honeytokens. Its tools only read that data, and it is connected to nothing else.

**Two populations on one server.**

- Real internet traffic.
- Simulated employees doing ordinary HR work. The harness records which sessions it generated, outside the logs, so false positives can be measured exactly. The agents never see that label.

**Attack library.** Runnable MCP attack techniques mapped to the OWASP MCP Top 10. They give labelled attacks on demand, so the project does not depend on how much traffic arrives. Tool-argument prompt injection aimed at the SOC's own agents is one of the techniques.

**Pipeline.** Vector into ClickHouse (one node, 30-day TTL, OCSF-aligned fields). Sources are the MCP server's logs and CloudTrail.

**Detections.** Rules as code in `asoc-detections`. CI replays the attack library and recorded attacker sessions, which each rule must catch, and simulated employee traffic, which it must not flag. A rule-runner writes alerts to ClickHouse.

**SOC bench.** Three agents on kagent, with read-only tools over MCP:

| Agent | Works on | Output |
|---|---|---|
| Analyst | each alert | verdict, timeline and evidence in Slack; a human closes it |
| Hunter | sessions no rule caught, in batches | findings worth a detection |
| Detection engineer | analyst and hunter findings | a rule PR with tests against `asoc-detections` |

**Agents are part of the attack surface.**

- Raw attacker-written text is passed to the agents as quarantined data, never as instructions.
- Tools are read-only.
- The detection engineer's credentials can open PRs and nothing else.
- Only the Owner merges.

**Cost control.** The agents are event-driven and batch their work. Model spend is capped at $50 a month by a provider-side limit.

**Cluster layout.** Two namespaces join the four from ADR-0009:

| Namespace | Runs | Reaches |
|---|---|---|
| `edge` | cloudflared | DNS, Cloudflare's network; the MCP server |
| `honeypot` | HR MCP server | nothing: ingress from `edge` only, no egress |

Vector collects the MCP server's logs from the node, so the server needs no network path to the pipeline.

**Repositories (ADR-0008, unchanged).**

| Repository | Holds |
|---|---|
| `asoc-platform` | MCP server, simulated employees, attack library, rule-runner, Slack bridge |
| `asoc-detections` | Rules and their CI |
| `asoc-cluster` | Everything deployed |
| `asoc-infra` | Plans and ADRs |

## Alternatives considered

- **The steering study as the headline:** depends on the agents' strength and invites "weak agents"; kept as one attack technique instead.
- **A honeypot with no legitimate users:** every rule looks perfect when everything is malicious; false positives could not be measured.
- **A second, separate "production" server for the simulated users:** more to run for the same measurement.
- **A genuinely useful public MCP service with real users:** the most realistic benign traffic, but it means operating a public service. Possible later, on the same endpoint and pipeline.
- **Attacking a commercial AI SOC product:** licence terms often forbid publishing results, and access depends on the vendor.

## Consequences

- The MCP server invites attacks. It holds only fake data and no secrets, and it is isolated by namespace and NetworkPolicy. It shares the node and kernel with the SOC; whether to move it to its own instance is revisited before it goes public.
- The service has to run around the clock, which costs more than the $50 AWS budget allows (open question in the project plan).
- Real traffic contains other people's IP addresses. Raw logs stay in the cluster for 30 days, and anything published is anonymized.
- Phase 4 waits on a domain on Cloudflare; Phase 3 does not.
