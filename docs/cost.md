# Cost

Estimates for `us-east-1` from AWS list prices, checked 2026-12-09. The "Measured" section replaces them once the lab has run for a while.

Budget: $100/month on the account (raised from $50 on 2026-12-10 to run 24/7), alerting at 50%, 80% and 100% of actual spend and at 100% of forecast. Model API spend (about $50/month) is billed outside AWS and is not counted here.

## Estimate

| Item | Price | Running 24/7 | Node stopped |
|---|---|---|---|
| EC2 `t3a.xlarge`, Spot (`us-east-1a`, last 30 days: $0.0495 to $0.0626/hour) | about 1/3 of on demand ($0.1504/hour) | $36 to $46 | $0 |
| CPU surplus credits (unlimited mode) | $0.05 per vCPU-hour above baseline | $0 expected; alarmed | $0 |
| EBS gp3 root volume, 100 GB | $0.08/GB-month | $8.00 | $8.00 |
| Public IPv4 address (auto-assigned, released on stop) | $0.005/hour | $3.65 | $0 |
| KMS customer-managed keys (state, foundation) | $1/key-month, plus $1 for each of the first two yearly rotations | $2.00 | $2.00 |
| CloudTrail, first copy of management events | free | $0 | $0 |
| S3 archive and state storage | $0.023/GB-month; logs are MBs | < $0.10 | < $0.10 |
| EventBridge, AWS service events to the default bus | free | $0 | $0 |
| SQS requests | first 1M/month free | $0 expected | $0 |
| CloudWatch alarm (1) | first 10 free | $0 | $0 |
| **Total** | | **~ $50 to $60** | **~ $10** |

## What this means

- **24/7 fits the budget on Spot.** The node runs always on as a persistent Spot request (ADR-0010's always-on SOC needs it). On demand it would be about $124/month in total; `spot = false` in the lab stack switches back.
- **Interruptions:** Spot can reclaim the node with two minutes' notice. It then stops, keeps its disk, and starts again when capacity returns, so the cluster comes back with its data; logs queue in SQS meanwhile. `scripts/node.sh down` still stops it by hand.
- No max price is set, so Spot never charges more than the on-demand rate.
- The node is the only meaningful cost; Spot prices change, so the measured figures below are what count. A stopped node keeps its disk (and the cluster's data) and costs about $10/month in total.
- Read-only management events raise SQS request volume. At lab scale this should stay inside the free tier; check the SQS request count after the first week.
- Not used, for cost: NAT gateway (~$33/month), VPC endpoints (~$7/month each), VPC Flow Logs, CloudTrail data events, GuardDuty.

Sources: [EC2 T3 pricing](https://aws.amazon.com/ec2/instance-types/t3/), [Spot price history](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/using-spot-instances-history.html), [Spot interruption behavior](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/interruption-behavior.html), [EBS pricing](https://aws.amazon.com/ebs/pricing/), [VPC pricing (public IPv4)](https://aws.amazon.com/vpc/pricing/), [KMS pricing](https://aws.amazon.com/kms/pricing/), [CloudTrail pricing](https://aws.amazon.com/cloudtrail/pricing/), [EventBridge read-only events](https://docs.aws.amazon.com/eventbridge/latest/userguide/eb-service-event-cloudtrail-management.html).

## Measured

TBD after Phase 1 has run for a few days (from Cost Explorer).
