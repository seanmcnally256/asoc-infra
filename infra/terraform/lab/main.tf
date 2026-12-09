# Destroyable part of the lab: network, k3s node and the ingest hot path.
# Depends on the foundation stack (the trail that feeds EventBridge, and the
# alerts topic). The topic ARN is built from its name rather than looked up,
# so this stack can be planned before foundation exists (CI plans both in one
# pull request and applies foundation first).

data "aws_caller_identity" "current" {}
data "aws_partition" "current" {}
data "aws_region" "current" {}

locals {
  alerts_topic_arn = "arn:${data.aws_partition.current.partition}:sns:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:${var.project}-alerts"
}

module "network" {
  source = "../modules/network"

  name              = var.project
  cidr_block        = var.vpc_cidr
  availability_zone = var.availability_zone
}

module "node" {
  source = "../modules/k3s-node"

  name               = "${var.project}-k3s-01"
  subnet_id          = module.network.subnet_id
  security_group_ids = [module.network.node_security_group_id]
  vpc_cidr           = var.vpc_cidr
  instance_type      = var.instance_type
  cpu_credits        = var.cpu_credits
  root_volume_gb     = var.root_volume_gb
  k3s_version        = var.k3s_version
  gitops_repository  = var.gitops_repository
  gitops_path        = var.gitops_path
  alarm_topic_arn    = local.alerts_topic_arn
}

module "ingest" {
  source = "../modules/ingest"

  name                 = var.project
  reader_principal_arn = module.node.role_arn
}

# The node may assume the reader role, and nothing else beyond SSM.
data "aws_iam_policy_document" "node_assumes_reader" {
  statement {
    actions   = ["sts:AssumeRole"]
    resources = [module.ingest.reader_role_arn]
  }
}

resource "aws_iam_role_policy" "node_assumes_reader" {
  name   = "assume-ingest-reader"
  role   = module.node.role_name
  policy = data.aws_iam_policy_document.node_assumes_reader.json
}
