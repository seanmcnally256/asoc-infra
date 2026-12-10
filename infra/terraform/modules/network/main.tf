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
# container registries, AWS APIs and SSM; 80 for Ubuntu package mirrors
# (plus the Cloudflare Tunnel rules below, to two Cloudflare ranges only).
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

# Cloudflare Tunnel: cloudflared (asoc-cluster, edge namespace) dials out to
# Cloudflare's tunnel edge on 7844, over QUIC (UDP) or HTTP/2 (TCP). Limited
# to the edge's two published ranges (region1 and region2.v2.argotunnel.com),
# not the whole internet. This is how the honeypot is served without any
# inbound rule.
locals {
  cloudflare_tunnel = {
    for pair in setproduct(["198.41.192.0/24", "198.41.200.0/24"], ["udp", "tcp"]) :
    "${pair[1]}-${pair[0]}" => { cidr = pair[0], protocol = pair[1] }
  }
}

resource "aws_vpc_security_group_egress_rule" "cloudflare_tunnel" {
  for_each = local.cloudflare_tunnel

  security_group_id = aws_security_group.node.id
  description       = "Cloudflare Tunnel edge (${upper(each.value.protocol)} 7844)"
  ip_protocol       = each.value.protocol
  from_port         = 7844
  to_port           = 7844
  cidr_ipv4         = each.value.cidr
}
