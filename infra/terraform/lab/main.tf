# Destroyable part of the lab: network, k3s node, workload identity and the
# ingest hot path. Depends on the foundation stack (the trail that feeds
# EventBridge, and the alerts topic). The topic ARN is built from its name
# rather than looked up, so this stack can be planned before foundation exists
# (CI plans both in one pull request and applies foundation first).

data "aws_caller_identity" "current" {}
data "aws_partition" "current" {}
data "aws_region" "current" {}

locals {
  alerts_topic_arn = "arn:${data.aws_partition.current.partition}:sns:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:${var.project}-alerts"

  # Vector's service account in asoc-cluster; the only one the ingest role trusts.
  vector_namespace       = "soc-ingest"
  vector_service_account = "vector"
}

module "network" {
  source = "../modules/network"

  name              = var.project
  cidr_block        = var.vpc_cidr
  availability_zone = var.availability_zone
}

module "identity" {
  source = "../modules/workload-identity"

  name = var.project
}

module "ingest" {
  source = "../modules/ingest"

  name                   = var.project
  oidc_provider_arn      = module.identity.provider_arn
  oidc_issuer_host       = module.identity.issuer_host
  reader_service_account = "${local.vector_namespace}:${local.vector_service_account}"
}

module "node" {
  source = "../modules/k3s-node"

  name                 = "${var.project}-k3s-01"
  subnet_id            = module.network.subnet_id
  security_group_ids   = [module.network.node_security_group_id]
  vpc_cidr             = var.vpc_cidr
  instance_type        = var.instance_type
  spot                 = var.spot
  cpu_credits          = var.cpu_credits
  root_volume_gb       = var.root_volume_gb
  k3s_version          = var.k3s_version
  gitops_repository    = var.gitops_repository
  gitops_path          = var.gitops_path
  alarm_topic_arn      = local.alerts_topic_arn
  oidc_issuer_url      = module.identity.issuer_url
  oidc_bucket          = module.identity.bucket_name
  oidc_jwks_key        = module.identity.jwks_key
  oidc_jwks_object_arn = module.identity.jwks_object_arn
  sops_age_parameter   = var.sops_age_parameter

  cluster_settings = {
    aws_region       = data.aws_region.current.region
    ingest_queue_url = module.ingest.queue_url
    ingest_role_arn  = module.ingest.reader_role_arn
  }
}
