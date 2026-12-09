output "instance_id" {
  description = "EC2 instance ID of the node."
  value       = aws_instance.node.id
}

output "role_arn" {
  description = "ARN of the node's IAM role."
  value       = aws_iam_role.node.arn
}

output "role_name" {
  description = "Name of the node's IAM role."
  value       = aws_iam_role.node.name
}
