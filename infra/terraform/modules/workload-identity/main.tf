# Workload identity for pods (ADR-0011): the k3s API server signs service
# account tokens as an OIDC issuer hosted in S3, and IAM trusts that issuer.
# A pod with a projected token for audience sts.amazonaws.com can then assume
# a role scoped to its own service account, the same pattern as IRSA on EKS.
# No pod needs the node's credentials, so the metadata service stays closed.
#
# The bucket holds two public objects: the discovery document (written here)
# and the signing keys (uploaded by the node at boot, because k3s creates its
# key pair on first start). Everything else in the bucket is private.

data "aws_region" "current" {}

locals {
  issuer_host = "${aws_s3_bucket.issuer.bucket}.s3.${data.aws_region.current.region}.amazonaws.com"
  issuer_url  = "https://${local.issuer_host}"
  jwks_key    = "openid/v1/jwks"
  public_keys = [".well-known/openid-configuration", local.jwks_key]
}

# A random suffix instead of the account ID (ADR-0006): this name is public.
# No access logs or versioning: two public, non-sensitive documents that are
# regenerated on every rebuild.
#trivy:ignore:AWS-0089
#trivy:ignore:AWS-0090
resource "aws_s3_bucket" "issuer" {
  bucket_prefix = "${var.name}-oidc-"
  force_destroy = true
}

# Public read is granted by bucket policy on two keys only; ACLs stay blocked.
#trivy:ignore:AWS-0087
#trivy:ignore:AWS-0093
resource "aws_s3_bucket_public_access_block" "issuer" {
  bucket                  = aws_s3_bucket.issuer.id
  block_public_acls       = true
  ignore_public_acls      = true
  block_public_policy     = false
  restrict_public_buckets = false
}

resource "aws_s3_bucket_ownership_controls" "issuer" {
  bucket = aws_s3_bucket.issuer.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

# SSE-S3: anonymous readers (AWS STS) cannot decrypt KMS-encrypted objects.
#trivy:ignore:AWS-0132
resource "aws_s3_bucket_server_side_encryption_configuration" "issuer" {
  bucket = aws_s3_bucket.issuer.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

data "aws_iam_policy_document" "issuer" {
  statement {
    sid       = "PublicOidcDocuments"
    actions   = ["s3:GetObject"]
    resources = [for key in local.public_keys : "${aws_s3_bucket.issuer.arn}/${key}"]

    principals {
      type        = "*"
      identifiers = ["*"]
    }
  }

  statement {
    sid       = "DenyInsecureTransport"
    effect    = "Deny"
    actions   = ["s3:*"]
    resources = [aws_s3_bucket.issuer.arn, "${aws_s3_bucket.issuer.arn}/*"]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }
}

resource "aws_s3_bucket_policy" "issuer" {
  bucket = aws_s3_bucket.issuer.id
  policy = data.aws_iam_policy_document.issuer.json

  depends_on = [aws_s3_bucket_public_access_block.issuer]
}

resource "aws_s3_object" "discovery" {
  bucket       = aws_s3_bucket.issuer.id
  key          = ".well-known/openid-configuration"
  content_type = "application/json"
  content = jsonencode({
    issuer                                = local.issuer_url
    jwks_uri                              = "${local.issuer_url}/${local.jwks_key}"
    response_types_supported              = ["id_token"]
    subject_types_supported               = ["public"]
    id_token_signing_alg_values_supported = ["RS256"]
  })
}

# S3 serves a certificate from a public CA, so IAM needs no thumbprint.
# IAM fetches the discovery document when the provider is created, so the
# document and the policy that makes it public must exist first.
resource "aws_iam_openid_connect_provider" "cluster" {
  url            = local.issuer_url
  client_id_list = ["sts.amazonaws.com"]

  depends_on = [aws_s3_object.discovery, aws_s3_bucket_policy.issuer]
}
