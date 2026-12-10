output "issuer_url" {
  description = "Service account token issuer (HTTPS URL of the bucket)."
  value       = local.issuer_url
}

output "issuer_host" {
  description = "Issuer without the scheme, as used in IAM condition keys."
  value       = local.issuer_host
}

output "provider_arn" {
  description = "IAM OIDC provider that trusts the cluster's service account tokens."
  value       = aws_iam_openid_connect_provider.cluster.arn
}

output "bucket_name" {
  description = "Bucket that hosts the issuer's documents."
  value       = aws_s3_bucket.issuer.bucket
}

output "jwks_object_arn" {
  description = "Object the node uploads the API server's signing keys to."
  value       = "${aws_s3_bucket.issuer.arn}/${local.jwks_key}"
}

output "jwks_key" {
  description = "Key of the signing-keys object within the bucket."
  value       = local.jwks_key
}
