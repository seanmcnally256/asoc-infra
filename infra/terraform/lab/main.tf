# Destroyable part of the lab: network, k3s node and the ingest hot path.
# Depends on the foundation stack (the trail that feeds EventBridge, and the
# alerts topic), found by name.

data "aws_sns_topic" "alerts" {
  name = "${var.name_prefix}-alerts"
}

module "network" {
  source = "../modules/network"

  name              = var.name_prefix
  cidr_block        = var.vpc_cidr
  availability_zone = var.availability_zone
}

module "node" {
  source = "../modules/k3s-node"

  name               = "${var.name_prefix}-k3s"
  subnet_id          = module.network.subnet_id
  security_group_ids = [module.network.node_security_group_id]
  instance_type      = var.instance_type
  cpu_credits        = var.cpu_credits
  root_volume_gb     = var.root_volume_gb
  k3s_version        = var.k3s_version
  alarm_topic_arn    = data.aws_sns_topic.alerts.arn
}

module "ingest" {
  source = "../modules/ingest"

  name                 = var.name_prefix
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
