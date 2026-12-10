# Project plan: an always-on agentic SOC for a public MCP server

> **MCP servers are the newest thing attackers probe. This lab puts one on the internet and lets an AI SOC learn to defend it.**

- **Architecture:** [ADR-0010](adr/0010-agentic-soc-for-a-public-mcp-server.md)
- **Realism ledger:** [realism.md](realism.md)

## The idea

A fictional company's HR system, full of fake data, is exposed to the internet as an MCP server. Whatever finds it is logged: every session, tool call and argument.

A bench of AI agents watches those logs around the clock. The bench:

- reviews new sessions;
- reports what looks malicious, with evidence, in Slack;
- turns what it finds into detection rules, shipped as pull requests that a human merges.

```
internet ─► Cloudflare Tunnel ─► HR MCP server (fake data) ─► logs ─► Vector ─► ClickHouse
                                                                                   │
                                     hunter agent: reviews new sessions ◄──────────┤
                                     analyst agent: triages alerts ◄── rule-runner ┘
                                                  │
                                                  ▼
                                    Slack: findings with evidence
                                                  │
                         detection-engineer agent ─► rule PR ─► CI ─► a human merges
```

**First, make it work. Then make it harder.** The plan builds the smallest loop that runs for real: a public server, logs flowing, agents reading them. Simulated users, an attack library and canaries are layers added once real traffic shows what is worth adding.

## Phases

| Phase | Delivers | Working result |
|---|---|---|
| 3 | Secrets, workload identity, ClickHouse and Vector (CloudTrail first) | Events land in ClickHouse within a minute |
| 4 | HR MCP server with generated fake data; Cloudflare Tunnel; MCP logs into ClickHouse | A live public MCP server, with every session visible |
| 5 | The SOC bench: kagent, a read-only ClickHouse tool, hunter and analyst agents, Slack | The bench reviews real sessions and reports findings in Slack |
| 6 | Detection-engineer agent; `asoc-detections` with tests; rule-runner | A finding becomes a merged rule that alerts on the next matching session |
| 7 | Always on, with dashboards and a write-up | What came in, what the bench caught, how fast rules shipped |

## Components

| Component | What it is | Repo |
|---|---|---|
| HR MCP server | Fictional company's HR system: directory, compensation, reviews, time off, documents. Generated fake data; read-only tools; structured logs of every session and tool call. | `asoc-platform` |
| Pipeline | Vector into ClickHouse, OCSF-aligned fields. CloudTrail is a second source. | `asoc-cluster` |
| SOC bench | Agents on kagent with read-only tools. **Hunter:** reviews new sessions in batches. **Analyst:** triages alerts. **Detection engineer:** turns findings into rule PRs with tests. | `asoc-cluster` |
| Detections | Rules as code. CI tests each rule against recorded sessions it must catch. | `asoc-detections` |
| Edge | Cloudflare Tunnel: public hostname, no inbound ports, rate limits. | `asoc-cluster` |

## What gets measured

| Metric | Meaning |
|---|---|
| Traffic | Sessions, clients and tool calls over time |
| Findings | Sessions the bench flagged, and how the Owner judged each one |
| Rules shipped | Agent-written rule PRs: passed CI, merged, rejected |
| Time to detection | From the first session showing a behaviour to a merged rule that catches it |
| Cost | Model spend per session reviewed and per rule shipped |

**Limitation, stated up front:** with no legitimate users, every visitor is a stranger, so false positives cannot be measured. The first later layer fixes that.

## Later layers

Added in this order if traffic is quiet, or once the loop runs and needs a harder test:

1. **Simulated employees.** Scripted clients doing ordinary HR work, so rules must catch attackers without flagging staff. This makes the false-positive rate measurable.
2. **Attack library.** Runnable MCP attacks mapped to the [OWASP MCP Top 10](https://owasp.org/www-project-mcp-top-10/), so detections can be tested on demand. It includes prompt injection through tool arguments, aimed at the bench itself.
3. **Canaries and honeytokens.** Planted records and credentials that show whether anything taken is ever used.

## Safety and ethics

- **All data is fake** and generated: no real people, and no real company's name, branding or domain. The fictional company uses the lab's own domain.
- **The MCP server is a decoy.** It is connected to nothing, and its tools only read the fake data.
- **A public page** states that the service is a research honeypot, that requests are logged, and what is in and out of scope: no denial of service, and nothing beyond the public endpoint.
- **Data handling:** raw logs stay in the cluster for 30 days. Anything published is anonymized and carries no IP addresses.
- **No content, data or rules from any employer.**
- **The agents read attacker-written text,** so it reaches them as quarantined data, never as instructions. Their tools are read-only, the detection engineer can only open PRs, and only the Owner merges.

## Budget

- **Model APIs:** $50 a month, enforced as a provider spend limit. The bench works in batches on new sessions, not on a polling loop.
- **AWS:** a public server has to run around the clock. The node at 24/7 (about $124 a month) does not fit within the $50 budget. This is an open question.
- **Slack:** free plan only.

## Open questions

- **Running 24/7:** raise the AWS budget, or move the always-on parts to a smaller instance.
- **Rule format** for `asoc-detections`: Python with YAML metadata, or Sigma. Decided in Phase 6.

## Earlier direction

The project first set out to test whether attacker-controlled log content could steer an agentic SOC into suppressing detections (decision log, 2026-12-09). That question lives on as a later layer: prompt injection through tool arguments, aimed at the bench. Related work: LogJack (arXiv:2604.15368), Poisoning the Watchtower (arXiv:2605.24421), LogInject (arXiv:2607.14493).
