# Realism ledger

Each part of the lab, the practice it stands for, and where the lab differs. Results from a SOC that does not look like production say little about production. This table is the answer to "that's not how real teams do it."

Rows are filled in as each phase lands. *planned* marks parts not built yet; *later* marks layers added after the first working loop.

## Components

| Lab component | Real-world equivalent | Lab difference | Status |
|---|---|---|---|
| Public HR MCP server | Internal tools exposed over MCP; exposed MCP servers are an actively probed attack surface (OWASP MCP Top 10) | A decoy: fake data, read-only tools, no backend | planned |
| Simulated employees *(later layer)* | Legitimate users whose activity detections must not flag | Scripted, so false positives are measured against known ground truth | later |
| Attack library mapped to the OWASP MCP Top 10 *(later layer)* | Adversary emulation (Stratus Red Team, Atomic Red Team) used to validate detections | MCP-specific; built for this lab | later |
| Detection-as-code with replay tests in CI | Detection engineering with tests and continuous validation (Panther, Sigma pipelines, purple-team automation) | Rule format decided in Phase 5 | planned |
| Analyst agent: verdict, timeline and evidence in Slack; a human closes | AI SOC analyst products in "augment" mode, the most common real deployment | None in kind | planned |
| Hunter and detection-engineer agents opening rule PRs | AI-assisted detection engineering delivered as pull requests a human merges (vendor-documented) | Continuous rather than ticket-driven | planned |
| ClickHouse with OCSF-aligned field names | SIEM data lakes; OCSF is the shared schema of AWS Security Lake and major SIEM vendors | One node, 30-day retention, low volume | planned |
| Vector for collection and parsing | Log pipelines (Vector, Cribl, Logstash) between sources and the SIEM | None in kind | planned |
| CloudTrail through EventBridge and SQS | Standard AWS log ingestion | Management events only, no data events (ADR-0005) | built |
| Cloudflare Tunnel in front of the server | Internet-facing services behind a CDN or WAF | None in kind | planned |
| Agents on kagent, read-only tools over MCP, attacker text quarantined | Agent platforms with tool access over MCP; prompt-injection controls vendors recommend | None in kind | planned |
| Human merges every rule | Universal for detection changes | One reviewer, the Owner | planned |

## Known differences

- **Scale.** One node, one service, low volume. Detection logic and agent behaviour are unaffected; throughput and cost per event are not representative.
- **No legitimate users yet.** Until simulated employees are added, every visitor is a stranger and false positives cannot be measured. Once added, their behaviour is scripted, so the false-positive rate holds for that script.
- **Unlabelled traffic.** Real traffic is classified by the bench and confirmed by the Owner; labelled attacks arrive with the attack library.

## Sources

- OWASP MCP Top 10: https://owasp.org/www-project-mcp-top-10/
- Panther, *Detection engine* (AI-proposed detection changes as pull requests): https://panther.com/product/detection-engine
- Vectra, *Agentic SOC explained: autonomy levels and real adoption*: https://www.vectra.ai/topics/agentic-soc
- Open Cybersecurity Schema Framework: https://schema.ocsf.io
- Stratus Red Team: https://stratus-red-team.cloud
