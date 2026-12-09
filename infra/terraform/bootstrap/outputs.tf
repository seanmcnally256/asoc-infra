output "state_bucket" {
  description = "Name of the Terraform state bucket used by the foundation and lab stacks."
  value       = aws_s3_bucket.state.id
}

output "state_kms_key_arn" {
  description = "KMS key that encrypts the state bucket by default."
  value       = aws_kms_key.state.arn
}
