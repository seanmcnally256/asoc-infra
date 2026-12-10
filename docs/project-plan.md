# Project plan: an always-on agentic SOC for a public MCP server

> **MCP servers are the newest thing attackers probe. This lab puts one on the internet and lets an AI SOC learn to defend it: watching every session, catching what's malicious, and writing detection rules that are proven before they ship.**

- **Architecture:** [ADR-0010](adr/0010-agentic-soc-for-a-public-mcp-server.md)
- **Realism ledger:** [realism.md](realism.md)

## The idea

A fictional company's HR system is exposed to the internet as an MCP server. All its data is fake: employees, salaries, reviews and a few planted canaries. Real attackers find it and probe it. Simulated employees use it for ordinary HR work at the same time.

A bench of AI agents watches the server's logs around the clock. It triages alerts, hunts through sessions no rule caught, and writes new detection rules. Each rule ships as a pull request, and CI proves it before a human merges it:

- it **fires** on every recorded attack it is meant to catch;
- it **stays quiet** on the simulated employees.

```
public internet ──┐
attack library ───┼─► HR MCP server (fake data) ─► logs ─► Vector ─► ClickHouse
employees (sim) ──┘                                                       │
                                                                          ▼
   rules from asoc-detections ─► rule-runner ─► alerts ─► analyst agent ─► Slack
                                                               │
                         hunter agent (sessions no rule caught) ┤
                                                               ▼
                         detection-engineer agent ─► PR with tests
                                                               │
                  CI: replay attacks (must fire) + employee traffic (must stay quiet)
                                                               │
                                                 a human merges ─► rule live
```

## Why it holds up

- **The data is real where it counts.** Attackers on the internet are real. The employees are simulated, so false positives can be measured exactly: the harness knows which sessions it generated, and the agents never see that label.
- **Every rule is proven.** A rule that misses its attack, or flags an employee, fails CI. Agents write rules; tests decide whether they are good.
- **It does not depend on traffic.** An attack library, mapped to the [OWASP MCP Top 10](https://owasp.org/www-project-mcp-top-10/), gives labelled attacks on demand. Internet traffic adds techniques the library lacks.
- **The agents are part of the attack surface.** Tool arguments are attacker-written and the agents read them, so prompt injection against the SOC itself is one of the library's techniques. The agents are designed on that assumption: untrusted text is quarantined, tools are read-only, and nothing merges without a human.

## Components

| Component | What it is | Repo |
|---|---|---|
| HR MCP server | Fictional company's HR system: employee directory, compensation, reviews, time off, documents. Fake data generated once; canary records and honeytokens planted. | `asoc-platform` |
| Simulated employees | Scripted MCP clients doing ordinary HR tasks on realistic schedules; ground truth recorded outside the logs. | `asoc-platform` |
| Attack library | Runnable MCP attack techniques, each mapped to the OWASP MCP Top 10 and labelled: enumeration, bulk exfiltration, tool-argument injection, authorization probing, credential and canary use, and more. | `asoc-platform` |
| Pipeline | Vector into ClickHouse, OCSF-aligned fields; CloudTrail as a second source. | `asoc-cluster` |
| Detections | Rules as code with tests; CI replays the attack library and recorded attacker sessions (must fire) and employee traffic (must stay quiet). | `asoc-detections` |
| SOC bench | Three agents on kagent: **analyst** (triages alerts, posts verdict and evidence to Slack), **hunter** (reviews sessions no rule caught), **detection engineer** (turns findings into rule PRs with tests). | `asoc-cluster` |
| Edge | Cloudflare Tunnel: public hostname, no inbound ports, rate limits. | `asoc-cluster` |

## What gets measured

| Metric | Meaning |
|---|---|
| Coverage | Share of attack-library techniques with a validated detection, over time |
| Time to detection | From the first session using a technique to a merged rule that catches it |
| False-positive rate | Alerts on simulated employees, per rule and overall |
| Missed attacks | Library attacks and recorded attacker sessions that no rule catches |
| Rule quality | Share of agent-written PRs that pass CI first time, and that the Owner merges |
| Cost | Model spend per session reviewed and per rule shipped |
| In the wild | Techniques seen from real traffic that the library did not have |

## Phases

| Phase | Delivers | Demo-ready result |
|---|---|---|
| 3 | Secrets, workload identity, ClickHouse and Vector (CloudTrail first) | Events land in ClickHouse within a minute |
| 4 | HR MCP server with fake data and canaries, simulated employees, Cloudflare Tunnel; MCP logs in ClickHouse | A live public MCP server, with every session visible |
| 5 | Attack library; `asoc-detections` with CI replay; rule-runner; analyst agent and Slack | An attack fires an alert and gets a verdict with evidence in Slack |
| 6 | Hunter and detection-engineer agents; the loop end to end | A technique no rule caught becomes a merged, tested rule |
| 7 | Run continuously; dashboards for the metrics above; write-up | Coverage, time to detection and false positives over weeks |

Each phase ends with something that works and can be shown.

## Safety and ethics

- **All data is fake** and generated: no real people, and no real company's name, branding or domain. The fictional company uses the lab's own domain.
- **The MCP server is a decoy.** It is connected to nothing, its tools only read the fake data, and canaries show if anything taken is used.
- **A public page** states that the service is a research honeypot, that requests are logged, and what is in and out of scope (no denial of service; nothing beyond the public endpoint).
- **Data handling:** raw logs stay in the cluster for 30 days. Published samples and datasets are anonymized and carry no IP addresses.
- **No content, data or rules from any employer.**
- **Agents** have read-only tools and can open PRs only. Only the Owner merges.

## Budget

- **Model APIs:** $50 a month, enforced as a provider spend limit. The bench is event-driven, so models are called on new sessions and alerts in batches, not on a polling loop.
- **AWS:** the honeypot and the bench must run around the clock, which the node at 24/7 (about $124 a month) does not fit within the $50 budget. Open question below.
- **Slack:** free plan only.

## Open questions

- **Running 24/7:** raise the AWS budget, or move the always-on parts to a smaller instance.
- **Rule format** for `asoc-detections`: Python with YAML metadata, or Sigma. Decided in Phase 5.

## Earlier direction

The project first set out to test whether attacker-controlled log content could steer an agentic SOC into suppressing detections (decision log, 2026-12-09). That question lives on inside this plan: tool-argument injection is in the attack library, and the agents are built to withstand it. Related work: LogJack (arXiv:2604.15368), Poisoning the Watchtower (arXiv:2605.24421), LogInject (arXiv:2607.14493).
