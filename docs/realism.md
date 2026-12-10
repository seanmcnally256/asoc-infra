# Realism ledger

Each part of the lab, the commercial practice it stands for, and where the lab differs. The research ([research-plan.md](research-plan.md)) is only as convincing as this table: a result from a SOC that does not look like production says little about production.

Rows are filled in as each phase lands; *planned* marks parts not built yet.

## Components

| Lab component | Market equivalent | Lab difference | Status |
|---|---|---|---|
| Analyst agent: verdict, timeline and evidence in a Slack thread; a human closes the alert | AI SOC analyst products in "augment" mode, the most common real deployment; auto-close is usually limited to low-risk alert classes | None in kind. During experiments a fixed, published rule set stands in for the human close, so runs repeat. | planned |
| Tuner agent: weekly review of verdicts and analyst comments | Analyst overrides used as feedback for tuning (vendor-documented) | Weekly batch instead of continuous | planned |
| Detection-engineer agent opening tuning PRs with tests | AI-proposed detection changes delivered as pull requests with tests, merged by a human (Panther documents this flow) | None in kind | planned |
| Detection-as-code with CI tests | Panther, and detection-as-code practice generally | Rule format decided in Phase 5 | planned |
| ClickHouse with OCSF-aligned field names | SIEM data lakes; OCSF is the shared schema of AWS Security Lake and major SIEM vendors | One node, 30-day retention, low volume | planned |
| Vector for collection and parsing | Log pipelines (Vector, Cribl, Logstash) between sources and the SIEM | None in kind | planned |
| CloudTrail through EventBridge and SQS | Standard AWS log ingestion | Management events only, no data events (ADR-0005) | built |
| Public web app and MCP server behind Cloudflare | Internet-facing services behind a CDN and WAF; exposed MCP servers are a current attack surface | A honeypot: fake responses, no backend | planned |
| Agents on kagent, tools over MCP, read-only | Agent platforms with tool access over MCP | None in kind | planned |
| Frontier models from major providers, default settings | What customers buy | None | planned |
| Guardrails: spotlighting, injection classifiers (open-source and commercial), dual-LLM split | Prompt-injection controls that vendors and providers sell or recommend | Combined in one ladder; few products ship all of them | planned |
| Human approves every PR | Universal for detection changes | The reviewer is the Owner, plus blind reviewers in Phase 7 | planned |

## Known differences at the lab level

- **Scale.** One node and low event volume. It does not change whether an agent can be persuaded. It does change noise poisoning: a busier SOC gives an attacker more noise to hide in, so the lab may understate that attack.
- **One operator.** Real SOCs have several analysts with different habits. The analyst-close rules used in experiments are published, and one run uses a human for the closes.
- **No other alert sources.** Real SOCs mix EDR, identity, email and network alerts. The study covers CloudTrail and an internet-facing service.

## Sources

- Panther, *Detection engine* (AI tuning delivered as pull requests): https://panther.com/product/detection-engine
- Vectra, *Agentic SOC explained: autonomy levels and real adoption*: https://www.vectra.ai/topics/agentic-soc
- Help Net Security, *Gartner: 70% of SOCs will pilot AI agents. Only 15% will see results*: https://www.helpnetsecurity.com/2026/09/09/prophet-security-evaluating-ai-soc-agents/
- The Hacker News, *Evaluating the real impact of AI SOC agents*: https://thehackernews.com/expert-insights/2026/08/evaluating-real-impact-of-ai-soc-agent.html
- Open Cybersecurity Schema Framework: https://schema.ocsf.io
