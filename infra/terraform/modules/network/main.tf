# One VPC, one public subnet, no NAT gateway (about $33/month saved).
# The node gets a public IPv4 address for outbound traffic only: its security
# group has no inbound rules, and operators reach it through SSM.

resource "aws_vpc" "this" {
  cidr_block           = var.cidr_block
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = {
    Name = var.name
  }
}

# Strip every rule from the VPC's default security group so nothing can use it.
resource "aws_default_security_group" "this" {
  vpc_id = aws_vpc.this.id
}

resource "aws_internet_gateway" "this" {
  vpc_id = aws_vpc.this.id

  tags = {
    Name = var.name
  }

  # Updated in place, the gateway stays attached to the old VPC, which then
  # cannot be deleted. Replacing it with the VPC detaches it first.
  lifecycle {
    replace_triggered_by = [aws_vpc.this.id]
  }
}

resource "aws_subnet" "public" {
  vpc_id                  = aws_vpc.this.id
  cidr_block              = var.cidr_block
  availability_zone       = var.availability_zone
  map_public_ip_on_launch = false

  tags = {
    Name = "${var.name}-public"
  }
}

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.this.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.this.id
  }

  tags = {
    Name = "${var.name}-public"
  }
}

resource "aws_route_table_association" "public" {
  subnet_id      = aws_subnet.public.id
  route_table_id = aws_route_table.public.id
}

resource "aws_security_group" "node" {
  name        = "${var.name}-node"
  description = "k3s node: no inbound; outbound HTTPS and HTTP only"
  vpc_id      = aws_vpc.this.id

  tags = {
    Name = "${var.name}-node"
  }
}

# Outbound to the internet is required: there is no NAT gateway and no VPC
# endpoints (cost). It is limited to the two ports the node needs: 443 for
# container registries, AWS APIs and SSM; 80 for Ubuntu package mirrors.
# DNS (VPC resolver) and time sync (169.254.169.123) are not filtered by
# security groups.
#trivy:ignore:AWS-0104
resource "aws_vpc_security_group_egress_rule" "https" {
  security_group_id = aws_security_group.node.id
  description       = "HTTPS to the internet"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  cidr_ipv4         = "0.0.0.0/0"
}

#trivy:ignore:AWS-0104
resource "aws_vpc_security_group_egress_rule" "http" {
  security_group_id = aws_security_group.node.id
  description       = "HTTP to Ubuntu package mirrors"
  ip_protocol       = "tcp"
  from_port         = 80
  to_port           = 80
  cidr_ipv4         = "0.0.0.0/0"
}
