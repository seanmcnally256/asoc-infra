# Cost

> Stub. Estimates are filled in during Phase 1 from current AWS pricing (with links), then replaced by measured spend.

Budget: $50/month on the account, with email alerts.

## Estimate (us-east-1)

| Item | Running 24/7 | Node stopped | Notes |
|---|---|---|---|
| EC2 `t3a.xlarge` (unlimited credits) | TBD | $0 | Surplus-credit charges alarmed |
| EBS gp3 root volume | TBD | TBD | Billed while stopped |
| Public IPv4 address | TBD | $0 | Auto-assigned, released on stop (no Elastic IP) |
| CloudTrail (first management-event trail) | TBD | TBD | |
| S3 archive + state buckets | TBD | TBD | |
| EventBridge, SQS | TBD | TBD | Expected to stay within free tiers |
| **Total** | TBD | TBD | |

## Measured

TBD after Phase 1.
