# ADR-0011: SOPS key from Parameter Store, and AWS access per service account

- **Status:** Accepted
- **Date:** 2026-12-09
- **Amends:** ADR-0004 (pod credentials)

## Context

Phase 3 brings the first secrets: ClickHouse passwords, and later the Cloudflare tunnel token, Slack tokens and model API keys. They are committed encrypted with SOPS, so the cluster needs the age private key. ADR-0009 requires a rebuilt node to come back with no manual step, so the key must reach a new node on its own.

The obvious place is AWS Systems Manager Parameter Store, read by the node's role at boot. But ADR-0004 lets one namespace, `soc-ingest`, reach the instance metadata service, so that Vector can read the ingest queue with the node's role. Any pod there could then also read the SOPS key and decrypt every secret in the cluster repository. Production clusters avoid this by giving pods their own AWS identity and keeping the node's credentials out of reach of every pod.

## Decision

**SOPS key.** One age key pair (X25519). The private key is a SecureString parameter, `/asoc/sops/age-key`, encrypted with the AWS-managed `aws/ssm` key. It was created by hand with the AWS CLI, so it is in neither git nor Terraform state. The public key goes in `asoc-cluster`'s `.sops.yaml`. On first boot the node copies the key from Parameter Store into the Secret `flux-system/sops-age`, without writing it to disk or the boot log. Flux decrypts with it.

**Workload identity.** The k3s API server signs service account tokens as an OIDC issuer hosted in S3, and IAM trusts that issuer. This is the IRSA pattern from EKS, built by hand:

- `modules/workload-identity`: a bucket whose name has a random suffix, an IAM OIDC provider for it, and the discovery document. Only two objects are public, the discovery document and the signing keys, and the bucket policy grants read on exactly those two.
- On first boot the node uploads the API server's signing keys (`/openid/v1/jwks`), because k3s creates its key pair on first start.
- The ingest reader role trusts exactly one subject, `system:serviceaccount:soc-ingest:vector`, with audience `sts.amazonaws.com`. Vector gets a projected token with that audience and the role ARN through environment variables. The AWS SDK does the rest.

**No pod reaches the node's credentials.**

- IMDSv2's hop limit drops from 2 to 1, so a token response from the metadata service cannot reach a pod.
- The CI check in `asoc-cluster` drops its `soc-ingest` exception, so NetworkPolicy blocks the metadata service everywhere.

That makes two independent layers.

**Node role.** Beyond SSM, the node role can read one parameter (the SOPS key) and write one object (the signing keys). It no longer assumes the ingest role.

**Identifiers stay out of the public repository.** Vector needs the queue URL and role ARN, and both contain the account ID. The boot script writes them to the ConfigMap `flux-system/cluster-settings`, and Flux substitutes them into manifests (`postBuild.substituteFrom`).

## Alternatives considered

- **The node role reads the key, and Vector keeps the node's role:** any pod in `soc-ingest` could read the SOPS key.
- **Copy the age key into the cluster by hand after each rebuild:** breaks the hands-off rebuild (ADR-0009).
- **The key in Terraform state:** state is encrypted, but the key would sit in every plan and state version.
- **Access keys for Vector in a SOPS secret:** long-lived credentials, the thing this design removes.
- **CloudFront in front of a private issuer bucket:** hides the bucket behind a random domain, but adds a distribution and an origin access control for two small public documents.
- **Bucket name with the account ID (ADR-0006):** the issuer URL is public, so the name uses a random suffix instead.

## Consequences

- The node role can overwrite the signing keys. Anyone with the node's credentials could then mint tokens for any role that trusts the issuer: today, read access to one queue. Because no pod can reach those credentials, this needs the node itself.
- A rebuild creates new signing keys, which invalidates tokens issued before it. Pods get fresh ones within minutes.
- The SOPS key is stored only in Parameter Store. If it is lost, the encrypted files must be re-encrypted under a new key. Parameter Store standard parameters keep version history.
- Decrypting locally (`sops edit`) needs the key from Parameter Store in `SOPS_AGE_KEY`; encrypting needs only the public key in `.sops.yaml`.
- `scripts/verify-cluster.sh` checks every layer: the Secret and ConfigMap exist; the published signing keys match the API server's; `soc-ingest/vector` can assume the ingest role and another service account cannot; and a pod cannot get a metadata session token even with no NetworkPolicy.
