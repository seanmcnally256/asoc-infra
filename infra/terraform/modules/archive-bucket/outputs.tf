output "bucket_name" {
  description = "Archive bucket name."
  value       = aws_s3_bucket.this.id
}

output "bucket_arn" {
  description = "Archive bucket ARN."
  value       = aws_s3_bucket.this.arn
}

output "policy_id" {
  description = "ID of the bucket policy, so the trail can be created after it exists."
  value       = aws_s3_bucket_policy.this.id
}
