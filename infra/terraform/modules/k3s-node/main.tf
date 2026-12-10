# Single-node k3s cluster on EC2.
#
# Access is through SSM Session Manager only (no SSH, no inbound ports).
# IMDSv2 hop limit 1: pods cannot obtain the node's credentials (ADR-0011);
# they get AWS access through their own service account tokens instead.
# NetworkPolicy also blocks the metadata endpoint for every pod (ADR-0009).
# The node role can do little: SSM, read the SOPS key, and publish the API
# server's token-signing keys, both at boot.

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
data "aws_caller_identity" "current" {}
data "aws_region" "current" {}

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
  description        = "k3s node: SSM access, and two first-boot tasks"
  assume_role_policy = data.aws_iam_policy_document.assume_ec2.json
}

resource "aws_iam_role_policy_attachment" "ssm_core" {
  role       = aws_iam_role.node.name
  policy_arn = "arn:${data.aws_partition.current.partition}:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

# The SOPS key parameter is a SecureString under the AWS-managed aws/ssm key,
# whose key policy already allows decryption through SSM within the account.
data "aws_iam_policy_document" "first_boot" {
  statement {
    sid       = "ReadSopsKey"
    actions   = ["ssm:GetParameter"]
    resources = ["arn:${data.aws_partition.current.partition}:ssm:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:parameter${var.sops_age_parameter}"]
  }

  statement {
    sid       = "PublishSigningKeys"
    actions   = ["s3:PutObject"]
    resources = [var.oidc_jwks_object_arn]
  }
}

resource "aws_iam_role_policy" "first_boot" {
  name   = "first-boot"
  role   = aws_iam_role.node.id
  policy = data.aws_iam_policy_document.first_boot.json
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

  # Persistent Spot with stop-on-interruption keeps the disk, and with it the
  # cluster's data; Spot restarts the node when capacity returns. No max price
  # is set, so the price is capped at the on-demand rate.
  dynamic "instance_market_options" {
    for_each = var.spot ? [1] : []
    content {
      market_type = "spot"
      spot_options {
        spot_instance_type             = "persistent"
        instance_interruption_behavior = "stop"
      }
    }
  }

  user_data = templatefile("${path.module}/user-data.sh.tftpl", {
    k3s_version       = var.k3s_version
    k3s_version_url   = replace(var.k3s_version, "+", "%2B")
    cluster_cidr      = var.cluster_cidr
    service_cidr      = var.service_cidr
    gitops_repository = var.gitops_repository
    gitops_branch     = var.gitops_branch
    gitops_path       = var.gitops_path
    region            = data.aws_region.current.region
    oidc_issuer_url   = var.oidc_issuer_url
    oidc_bucket       = var.oidc_bucket
    oidc_jwks_key     = var.oidc_jwks_key
    sops_parameter    = var.sops_age_parameter
    cluster_settings  = var.cluster_settings
  })
  # The node is cattle: changing its first-boot script rebuilds it.
  user_data_replace_on_change = true

  credit_specification {
    cpu_credits = var.cpu_credits
  }

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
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
