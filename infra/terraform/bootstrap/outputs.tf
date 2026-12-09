output "state_bucket" {
  description = "Name of the Terraform state bucket used by the foundation and lab stacks."
  value       = aws_s3_bucket.state.id
}

output "state_kms_key_arn" {
  description = "KMS key that encrypts the state bucket by default."
  value       = aws_kms_key.state.arn
}

output "ci_plan_role_arn" {
  description = "Role GitHub Actions assumes to plan (pull requests and the drift check). Store as the AWS_PLAN_ROLE_ARN secret."
  value       = aws_iam_role.ci_plan.arn
}

output "ci_apply_role_arn" {
  description = "Role GitHub Actions assumes to apply from main. Store as the AWS_APPLY_ROLE_ARN environment secret."
  value       = aws_iam_role.ci_apply.arn
}
