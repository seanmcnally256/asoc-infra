output "queue_url" {
  description = "URL of the CloudTrail ingest queue."
  value       = aws_sqs_queue.events.id
}

output "queue_arn" {
  description = "ARN of the CloudTrail ingest queue."
  value       = aws_sqs_queue.events.arn
}

output "dlq_url" {
  description = "URL of the dead-letter queue."
  value       = aws_sqs_queue.dlq.id
}

output "reader_role_arn" {
  description = "Role Vector assumes to drain the queue."
  value       = aws_iam_role.reader.arn
}
