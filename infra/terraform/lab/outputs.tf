output "node_instance_id" {
  description = "EC2 instance ID of the k3s node (used by scripts/node.sh)."
  value       = module.node.instance_id
}

output "ingest_queue_url" {
  description = "CloudTrail ingest queue URL (used by Vector and scripts/verify-ingest.sh)."
  value       = module.ingest.queue_url
}

output "ingest_dlq_url" {
  description = "Dead-letter queue URL."
  value       = module.ingest.dlq_url
}

output "ingest_reader_role_arn" {
  description = "Role Vector assumes with its service account token to drain the ingest queue."
  value       = module.ingest.reader_role_arn
}

output "oidc_issuer_url" {
  description = "Issuer of the cluster's service account tokens, trusted by IAM (ADR-0011)."
  value       = module.identity.issuer_url
}
