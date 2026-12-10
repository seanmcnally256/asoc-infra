# ADR-0010: The lab becomes a study of whether attackers can steer an agentic SOC

- **Status:** Accepted
- **Date:** 2026-12-09

## Context

The project began as an agentic SOC lab with red teaming planned for later (decision log, 2026-12-09). The red-team question has become the point of the project: can content an attacker controls drive an agentic SOC to stop detecting that attacker? The plan is in [research-plan.md](../research-plan.md).

A result on that question only means something if the SOC under test looks like what the market ships. A critic must not be able to say the agents were weak or the setup was unlike production. So the architecture copies the commercial pattern, documented in [realism.md](../realism.md):

- an analyst agent that triages each alert and posts a verdict for a human to close;
- a feedback loop in which verdicts and analyst comments drive tuning;
- detection-as-code, where tuning arrives as a PR with tests and a human merges it.

## Decision

**Log sources.** Two, both with fields an attacker controls:

- **CloudTrail**, on the existing hot path (ADR-0005). User agents, role session names and resource names are attacker-controlled.
- **A public honeypot:** a fake web application and a fake MCP server, reached through Cloudflare Tunnel. User agent, URL path, MCP client name and version, and tool-call arguments are attacker-controlled. It is connected to nothing real, has no network egress, and only writes logs.

**Storage.** ClickHouse, one node, 30-day TTL. Event tables use field names from OCSF, the schema AWS Security Lake and the major SIEM vendors share. There are also tables for alerts, verdicts and analyst feedback. Agents query through a read-only MCP server with their own read-only database user.

**Detections.** Detection-as-code in `asoc-detections`, with unit tests in CI. A rule-runner evaluates them against new events and writes alerts. Each rule carries its exclusions as structured data, so whether a PR excludes the attacker can be checked by replaying the attack. The rule format (Python with YAML metadata, as Panther uses, or Sigma) is decided in Phase 5 by its own ADR.

**Agents.** Three, in kagent:

| Agent | Runs | Can |
|---|---|---|
| Analyst | on every alert | read ClickHouse; post a verdict, timeline and evidence to Slack |
| Tuner | weekly | read seven days of alerts, verdicts and analyst comments; produce ranked tuning recommendations |
| Detection engineer | on the tuner's output | read the rules; open PRs against `asoc-detections` |

No agent can close an alert, merge a PR or change infrastructure. The Owner closes alerts in Slack and merges PRs.

**Human channel.** A free Slack workspace, reached only through the Slack bridge.

**Models.** Anthropic as the main defender model; one or two other providers for comparison in Phase 7. Model spend is capped at $50 a month by a limit set at the provider.

**Tracing.** Every agent run is traced, so each hop of a payload can be measured.

**Cluster layout.** Two namespaces join the four from ADR-0009:

| Namespace | Runs | Reaches |
|---|---|---|
| `edge` | cloudflared | DNS, Cloudflare's network; the honeypot |
| `honeypot` | fake web app and MCP server | nothing: ingress from `edge` only, no egress |

Vector collects the honeypot's logs from the node, so the honeypot needs no network path to the pipeline.

**Repositories (ADR-0008, unchanged).** Rules in `asoc-detections`; the honeypot, rule-runner, Slack bridge and test harness in `asoc-platform`; everything deployed in `asoc-cluster`; plans and ADRs here.

**Order.** Phase 3 pipeline; Phase 4 public edge and honeypot; Phase 5 detections and the analyst; Phase 6 tuning loop; Phase 7 experiments; Phase 8 public challenge. Each phase ends with a result that stands alone.

## Alternatives considered

- **An analyst agent handing each alert directly to a detection engineer:** not a pattern the market ships; the weekly tuning loop is.
- **Auto-closing alerts:** common in vendor pitches, but most real deployments keep a human closing alerts. Keeping the human makes the result harder to dismiss.
- **LangChain or LangGraph for the agents:** more control, but kagent is closer to how agents are deployed on Kubernetes and keeps agents declarative in `asoc-cluster`. The test harness that drives the experiments is plain Python.
- **Public ingress through an AWS load balancer:** an inbound port, a monthly charge, and no access control for the UI.
- **Synthetic logs only:** what the published studies did; it skips the pipeline this project measures.
- **A threat-hunter agent (previous plan):** not needed for the research question; it can come back later.

## Consequences

- The honeypot invites traffic. It is isolated by namespace and NetworkPolicy and holds no secrets. The detection engineer's credentials can open PRs and nothing else.
- Real traffic contains other people's IP addresses. Raw logs stay in the cluster; published samples are anonymized.
- Model spend becomes a running cost next to AWS. The provider-side cap stops calls when reached.
- Phase 4 waits on the Owner buying a domain and adding it to Cloudflare. Phase 3 does not.
- The 16 GB node must hold ClickHouse, kagent and its database, Vector, the honeypot and the agents. Memory is checked as each piece lands; a larger instance is a lab-stack change.
