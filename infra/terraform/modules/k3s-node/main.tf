# Single-node k3s cluster on EC2.
#
# Access is through SSM Session Manager only (no SSH, no inbound ports).
# IMDSv2 hop limit is 2 so that one pod (Vector) can use the node's role;
# NetworkPolicy blocks the metadata endpoint for every other pod (ADR-0009).
# The node role itself can do little: SSM, and assume the ingest role
# (granted by the caller).

# Two CIDRs overlap when they agree on the shorter of their two prefixes.
locals {
  cluster_ranges = [var.cluster_cidr, var.service_cidr]
  cluster_overlaps_vpc = anytrue([
    for range in local.cluster_ranges :
    cidrhost("${split("/", var.vpc_cidr)[0]}/${min(split("/", var.vpc_cidr)[1], split("/", range)[1])}", 0) ==
    cidrhost("${split("/", range)[0]}/${min(split("/", var.vpc_cidr)[1], split("/", range)[1])}", 0)
  ])
}

data "aws_ssm_parameter" "ami" {
  name = var.ami_ssm_parameter
}

data "aws_partition" "current" {}

data "aws_iam_policy_document" "assume_ec2" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "node" {
  name               = var.name
  description        = "k3s node: SSM access and assuming the ingest role"
  assume_role_policy = data.aws_iam_policy_document.assume_ec2.json
}

resource "aws_iam_role_policy_attachment" "ssm_core" {
  role       = aws_iam_role.node.name
  policy_arn = "arn:${data.aws_partition.current.partition}:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_instance_profile" "node" {
  name = var.name
  role = aws_iam_role.node.name
}

resource "aws_instance" "node" {
  ami                         = data.aws_ssm_parameter.ami.insecure_value
  instance_type               = var.instance_type
  subnet_id                   = var.subnet_id
  vpc_security_group_ids      = var.security_group_ids
  iam_instance_profile        = aws_iam_instance_profile.node.name
  associate_public_ip_address = true
  ebs_optimized               = true
  monitoring                  = false

  user_data = templatefile("${path.module}/user-data.sh.tftpl", {
    k3s_version       = var.k3s_version
    k3s_version_url   = replace(var.k3s_version, "+", "%2B")
    cluster_cidr      = var.cluster_cidr
    service_cidr      = var.service_cidr
    gitops_repository = var.gitops_repository
    gitops_branch     = var.gitops_branch
    gitops_path       = var.gitops_path
  })
  # The node is cattle: changing its first-boot script rebuilds it.
  user_data_replace_on_change = true

  credit_specification {
    cpu_credits = var.cpu_credits
  }

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 2
    instance_metadata_tags      = "disabled"
  }

  root_block_device {
    volume_type           = "gp3"
    volume_size           = var.root_volume_gb
    encrypted             = true
    delete_on_termination = true
  }

  tags = {
    Name = var.name
  }

  volume_tags = {
    Name = var.name
  }

  lifecycle {
    ignore_changes = [ami]

    # An overlap misroutes pod traffic: pods lose the API server, DNS and the
    # internet, because the node's own address falls inside the pod range.
    precondition {
      condition     = !local.cluster_overlaps_vpc
      error_message = "vpc_cidr (${var.vpc_cidr}) overlaps the cluster's pod (${var.cluster_cidr}) or service (${var.service_cidr}) range."
    }
  }
}

# Unlimited mode never throttles but bills surplus credits when the 24h
# average CPU exceeds the baseline. Alert as soon as that starts.
resource "aws_cloudwatch_metric_alarm" "surplus_credits_charged" {
  alarm_name          = "${var.name}-surplus-cpu-credits-charged"
  alarm_description   = "The k3s node is being billed for surplus CPU credits."
  namespace           = "AWS/EC2"
  metric_name         = "CPUSurplusCreditsCharged"
  statistic           = "Maximum"
  period              = 3600
  evaluation_periods  = 1
  threshold           = 0
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [var.alarm_topic_arn]

  dimensions = {
    InstanceId = aws_instance.node.id
  }
}
