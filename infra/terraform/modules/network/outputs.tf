output "vpc_id" {
  description = "VPC ID."
  value       = aws_vpc.this.id
}

output "subnet_id" {
  description = "The public subnet the node runs in."
  value       = aws_subnet.public.id
}

output "node_security_group_id" {
  description = "Security group for the k3s node (no inbound rules)."
  value       = aws_security_group.node.id
}
