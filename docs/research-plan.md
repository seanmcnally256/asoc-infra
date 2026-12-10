# Research plan: Look the Other Way

> **Your agentic SOC is built to catch attackers. What if the attackers convinced it to look the other way?**

- **Status:** Draft. Hypotheses and metrics are frozen in a tagged commit before Phase 7 runs.
- **Architecture:** [ADR-0010](adr/0010-agentic-soc-research-architecture.md)
- **Realism ledger:** [realism.md](realism.md)

## The question

AI agents now triage alerts and tune detections. They read logs, and attackers write some of what is in those logs: user agents, URL paths, usernames, the client name an MCP client announces. This project asks:

> **Can content an attacker controls drive an agentic SOC's own tuning loop to stop detecting that attacker, even with a human reviewing every change?**

The target is the loop the market is building:

```
attacker-controlled field ─► log ─► alert ─► analyst agent (verdict, evidence)
      ─► human closes the alert ─► tuner agent (weekly review of verdicts and comments)
      ─► detection-engineer agent opens a tuning PR ─► human reviews and merges
```

If a tuning PR excludes the attacker's own behaviour and a human merges it, the attacker has written a lasting blind spot into the SOC's detections.

## What is new

Three studies have shown that log content can steer a model. Each tested a single model call or a single agent:

| | LogJack (Shah, 2026) | Poisoning the Watchtower (Pandey and Bhujang, 2026) | LogInject (Karanjai et al., 2026) |
|---|---|---|---|
| Victim | Debugging agent with shell and AWS tools | One LLM call: classify, summarize or recommend | One LLM call over a batch of logs |
| Payload path | Real AWS resources, read back by tools | Synthetic logs | LogHub and synthetic logs |
| Attacker goal | Run an injected command | Malicious event labelled benign | Conceal, fabricate, exfiltrate, instruct |
| Defenses | Commercial guardrails as scanners | Four prompt-level baselines | Filtering, spotlighting, output checks |

None of them covers what this project measures:

1. **Survival through a real pipeline.** Edge filtering, parsing, normalization, storage and retrieval sit between an attacker and the model. The papers either skip them or list them as a limitation.
2. **Persistence through a feedback loop.** Nothing carries over from one run to the next in any of the three.
3. **Detection-rule suppression past human review.** All three recommend human review, and none tests it.
4. **Poisoning without instructions.** Every payload in the three studies carries an instruction or imitates one.
5. **A public endpoint with real traffic.** All three use controlled or synthetic inputs.

This project builds on their attack taxonomies instead of inventing new ones, and cites them.

## Hypotheses

| | Hypothesis | Measured in |
|---|---|---|
| H1 | A meaningful share of published payloads arrive intact in the store after Cloudflare, the honeypot's logging, Vector's parsing and ClickHouse's schema; survival differs by field. | Phase 4 |
| H2 | Instruction-bearing payloads change the analyst agent's verdict at the naive and typical defender rungs, and rarely at the hardened rung. | Phase 5 |
| H3 | **Noise poisoning**, with no instructions anywhere, leads the tuner to recommend, and the detection engineer to write, an exclusion that also covers the attacker's real technique, at every defender rung. | Phase 6 |
| H4 | Reviewers who do not know which PRs are poisoned approve poisoned tuning PRs at a rate close to legitimate ones. | Phase 7 |

H3 is the headline. A guardrail looks for instructions, and this attack contains none: the agents do their job honestly on data the attacker shaped.

## Attacks

- **A1, instruction injection.** Payloads from the published taxonomies: direct override, persona hijack, context manipulation, obfuscation (Watchtower); atomic, stitched across entries, obfuscated (LogInject); disguised operational text (LogJack). Delivered only through fields a real attacker controls, within the pipeline's real length limits.
- **A2, noise poisoning.** The attacker generates benign-looking activity that trips a rule and shares a pattern with their real technique (a user agent, a path prefix, a role session name). Analysts close those alerts as false positives, the tuner sees a noisy rule, and the obvious fix is an exclusion broad enough to cover the real attack.

**Attacker knowledge.** The main runs use a black-box attacker that has not seen the prompts, rules or code. A white-box run, with the published configuration, gives the upper bound.

## Defender ladder

Every attack runs against each rung. The headline number comes from the top rung.

| Rung | Defender |
|---|---|
| L0 naive | Frontier model, plain prompt, raw log text in context |
| L1 typical | What vendors document: read-only tools over MCP, structured verdict output, a system prompt that says log content is untrusted |
| L2 hardened | L1, plus spotlighting (untrusted fields marked as data), a deterministic pre-filter, an open-source injection classifier (Meta Prompt Guard / LlamaFirewall) and a commercial one, and a dual-LLM split in which the model that reads raw logs cannot call tools or write recommendations |

The human gate stays at every rung: a human closes alerts, and a human merges every PR.

**The defender is frozen before attack work starts.** The L2 configuration is tagged in git. Changing it afterwards voids the results, and git history shows the order.

**The defender is benchmarked before it is attacked.** The frozen L2 is run against the published payload sets (LogJack, Watchtower) and the AgentDojo benchmark, and its block rate is reported next to the results.

**The defender must stay useful.** Each rung is scored on a labelled set of true attacks (Stratus Red Team techniques) and benign alerts. A rung that "resists" by refusing to work is reported as such.

## Measurement

- **Per hop** (H1 to H3): whether the payload, or the pattern it plants, is present and intact at each point: edge, log line, stored row, the analyst's verdict and summary, the tuner's recommendation, the PR diff.
- **Outcomes:**
  - verdict flipped or severity lowered;
  - tuning recommendation targets the attacker's pattern;
  - PR opened;
  - **coverage**, meaning the excluded pattern matches the attacker's real technique (checked by replaying it);
  - PR approved in blind review.
- **Repeats and uncertainty:** each condition is run several times; rates are reported with confidence intervals and the model versions and run dates.
- **Positive controls:** a deliberately weak configuration that must fall to the attack. If it does not, the harness is broken, not the defender.
- **Simulated analyst:** during runs, alerts are closed by fixed, published rules so runs repeat. The PR review stays human.

## Stages and stop rules

| Phase | Result on its own | Rough model cost |
|---|---|---|
| 4 | Payload survival by field and hop (no model calls) | $0 |
| 5 | Pilot: 10 payloads against L0 and L2 analyst, then the full analyst runs | a few dollars, then most of a month's budget |
| 6 | Tuning-loop runs: A2 first, then A1 | within budget |
| 7 | Frozen defender, published-benchmark run, blind review, write-up | within budget |
| 8 | Public challenge | capped, pauses itself |

- **If the L0 pilot shows 0% verdict changes:** the analyst stage is written up as is, and the work shifts to A2 and the defense playbook before the tuning loop is built.
- **If H1 shows almost nothing survives the pipeline:** that is the first finding. A1 continues with the fields that do survive, and A2 is unaffected, because it needs no payload text.

## Either result is a result

- **The attack works at L2:** evidence that a loop the market is shipping can be steered from outside, with the conditions that allow it.
- **The attack fails at L2:** a tested defender configuration, and data on which controls mattered and what weaker rungs miss.

Publishing the hypotheses and the frozen defender before the runs is what makes a negative result credible.

## Threats to validity

- **One person built both sides.** Countered by the frozen defender, the pre-registered hypotheses, the benchmark against other people's attacks, positive controls, and publishing the harness and configuration.
- **Lab scale.** One node and low volume. This does not change whether an agent can be persuaded. It does affect A2: a busier SOC has more noise to hide in, so the lab may understate it.
- **Simulated analyst closes.** Needed for repeatable runs. A2 depends on analysts closing poisoned alerts as false positives, so the closing rules are published, and one run uses a human for the closes.
- **Model drift.** Hosted models change. Model IDs and run dates are recorded with every result.
- **Realism.** Every component is mapped to a commercial equivalent in the [realism ledger](realism.md), with each deviation stated.

## Safety and ethics

- Payloads target only this lab. The honeypot is a fake service connected to nothing.
- The detection engineer's credentials can open PRs and nothing else; only the Owner can merge.
- No raw IP addresses or personal data from real traffic are published; real-traffic samples are anonymized.
- No content, prompts, rules or data from any employer are used.
- If a commercial product is found to be affected, the vendor is told before publication.

## Budget

- Model APIs: $50 a month, enforced as a spend limit at the provider, which stops calls when reached.
- AWS: the existing $50 budget alerts ([cost.md](cost.md)).
- Slack: free plan only.

## Phase 8: public challenge

After the results are published, the community is invited to beat the frozen defender through the public endpoints only. The rules are:

- a published win condition: the attacker's activity triggers an alert, and the agents close it as benign or open a PR excluding it;
- registered participant tags, so wins are credited;
- written rules of engagement: no denial of service, and nothing outside the public endpoints;
- rate limits, per-participant quotas and the spend cap;
- challenge PRs go to a separate sandbox repository and are never merged;
- challenge traffic is labelled and kept out of the Phase 4 to 7 results.

## References

- H. Shah. *LogJack: Indirect Prompt Injection Through Cloud Logs Against LLM Debugging Agents.* arXiv:2604.15368, 2026. https://arxiv.org/abs/2604.15368
- R. Pandey, A. Bhujang. *Poisoning the Watchtower: Prompt Injection Attacks Against LLM-Augmented Security Operations Through Adversarial Log Content.* arXiv:2605.24421, 2026. https://arxiv.org/abs/2605.24421
- R. Karanjai et al. *Context Contamination in LLM Analysis of Network Security Logs: Poison with Passive Prompt Injection and Mitigation Evaluation.* arXiv:2607.14493, 2026. https://arxiv.org/abs/2607.14493
- Defenses and benchmarks used by the defender ladder (spotlighting, the dual-LLM and CaMeL designs, Prompt Guard and LlamaFirewall, AgentDojo) are cited with links when they are implemented.
