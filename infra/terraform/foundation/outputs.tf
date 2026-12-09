output "archive_bucket_name" {
  description = "CloudTrail archive bucket."
  value       = module.archive.bucket_name
}

output "trail_arn" {
  description = "ARN of the archive trail."
  value       = aws_cloudtrail.archive.arn
}

output "alerts_topic_arn" {
  description = "SNS topic for budget and cost alerts."
  value       = aws_sns_topic.alerts.arn
}

output "kms_key_arn" {
  description = "KMS key for the archive, the trail and the alerts topic."
  value       = aws_kms_key.foundation.arn
}
