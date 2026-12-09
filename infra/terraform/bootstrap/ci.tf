# GitHub Actions access for the foundation and lab stacks (ADR-0007).
#
# - asoc-gha-plan: read-only. Assumable from pull requests in this repository
#   and from the main branch (the scheduled drift check).
# - asoc-gha-apply: administrator, minus the trust root below. Assumable only
#   from the GitHub environment that is restricted to the main branch.
#
# Neither role can change this stack: the CI trust root (these roles, the OIDC
# provider, the state bucket's configuration and its key) changes only through
# a reviewed PR plus a manual, Owner-approved apply.

data "aws_partition" "current" {}

locals {
  partition   = data.aws_partition.current.partition
  account_id  = data.aws_caller_identity.current.account_id
  github_host = "token.actions.githubusercontent.com"
  ci_role_arn = "arn:${local.partition}:iam::${local.account_id}:role/${var.project}-gha-*"

  # Immutable subject: repo:<owner>@<owner id>/<repo>@<repo id>:<context>.
  # The owner is fixed, so only this account's repositories can match at all;
  # repository names cannot contain "@", so the wildcard absorbs the name
  # only and the repository ID pins which one.
  github_subject = "repo:${var.github_owner}/*@${var.github_repository_id}"
}

resource "aws_iam_openid_connect_provider" "github" {
  url            = "https://${local.github_host}"
  client_id_list = ["sts.amazonaws.com"]
}

# ---------------------------------------------------------------------------
# Plan role (read-only)
# ---------------------------------------------------------------------------

data "aws_iam_policy_document" "ci_plan_trust" {
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.github.arn]
    }

    condition {
      test     = "StringEquals"
      variable = "${local.github_host}:aud"
      values   = ["sts.amazonaws.com"]
    }

    # Pull requests from branches of this repository (GitHub does not issue
    # OIDC tokens to workflows triggered by pull requests from forks) and the
    # main branch, for the scheduled drift check.
    condition {
      test     = "StringLike"
      variable = "${local.github_host}:sub"
      values = [
        "${local.github_subject}:pull_request",
        "${local.github_subject}:ref:refs/heads/main",
      ]
    }
  }
}

resource "aws_iam_role" "ci_plan" {
  name                 = "${var.project}-gha-plan"
  description          = "GitHub Actions: terraform plan (read-only)"
  assume_role_policy   = data.aws_iam_policy_document.ci_plan_trust.json
  max_session_duration = 3600
}

resource "aws_iam_role_policy_attachment" "ci_plan_read_only" {
  role       = aws_iam_role.ci_plan.name
  policy_arn = "arn:${local.partition}:iam::aws:policy/ReadOnlyAccess"
}

# ReadOnlyAccess cannot decrypt, so grant only what reading state needs.
# Plans run with -lock=false, so the role never writes the lock file.
data "aws_iam_policy_document" "ci_plan_state" {
  statement {
    sid       = "ReadState"
    actions   = ["s3:GetObject", "s3:ListBucket"]
    resources = [aws_s3_bucket.state.arn, "${aws_s3_bucket.state.arn}/*"]
  }

  statement {
    sid       = "DecryptState"
    actions   = ["kms:Decrypt"]
    resources = [aws_kms_key.state.arn]
  }
}

resource "aws_iam_role_policy" "ci_plan_state" {
  name   = "read-terraform-state"
  role   = aws_iam_role.ci_plan.id
  policy = data.aws_iam_policy_document.ci_plan_state.json
}

# ---------------------------------------------------------------------------
# Apply role (administrator, minus the trust root)
# ---------------------------------------------------------------------------

data "aws_iam_policy_document" "ci_apply_trust" {
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.github.arn]
    }

    condition {
      test     = "StringEquals"
      variable = "${local.github_host}:aud"
      values   = ["sts.amazonaws.com"]
    }

    # Only jobs that run in the apply environment, which the repository
    # restricts to the main branch.
    condition {
      test     = "StringLike"
      variable = "${local.github_host}:sub"
      values   = ["${local.github_subject}:environment:${var.github_apply_environment}"]
    }
  }
}

resource "aws_iam_role" "ci_apply" {
  name                 = "${var.project}-gha-apply"
  description          = "GitHub Actions: terraform apply from main"
  assume_role_policy   = data.aws_iam_policy_document.ci_apply_trust.json
  max_session_duration = 3600
}

resource "aws_iam_role_policy_attachment" "ci_apply_admin" {
  role       = aws_iam_role.ci_apply.name
  policy_arn = "arn:${local.partition}:iam::aws:policy/AdministratorAccess"
}

# Explicit denies win over AdministratorAccess. They stop the apply role from
# editing its own access or the state store's protections. They do not make
# the role safe against a malicious change: anything merged to main is trusted,
# which is why every change goes through a reviewed PR.
data "aws_iam_policy_document" "ci_apply_guard" {
  statement {
    sid    = "DenyChangingCiAccess"
    effect = "Deny"
    actions = [
      "iam:Add*",
      "iam:Attach*",
      "iam:Create*",
      "iam:Delete*",
      "iam:Detach*",
      "iam:PassRole",
      "iam:Put*",
      "iam:Remove*",
      "iam:Tag*",
      "iam:Untag*",
      "iam:Update*",
    ]
    resources = [
      local.ci_role_arn,
      aws_iam_openid_connect_provider.github.arn,
    ]
  }

  statement {
    sid    = "DenyChangingStateBucket"
    effect = "Deny"
    actions = [
      "s3:DeleteBucket",
      "s3:DeleteBucketPolicy",
      "s3:PutBucketAcl",
      "s3:PutBucketOwnershipControls",
      "s3:PutBucketPolicy",
      "s3:PutBucketPublicAccessBlock",
      "s3:PutBucketVersioning",
      "s3:PutEncryptionConfiguration",
      "s3:PutLifecycleConfiguration",
    ]
    resources = [aws_s3_bucket.state.arn]
  }

  statement {
    sid       = "DenyRewritingStateHistory"
    effect    = "Deny"
    actions   = ["s3:DeleteObjectVersion", "s3:PutObjectVersionAcl"]
    resources = ["${aws_s3_bucket.state.arn}/*"]
  }

  statement {
    sid       = "DenyWritingBootstrapState"
    effect    = "Deny"
    actions   = ["s3:PutObject", "s3:DeleteObject"]
    resources = ["${aws_s3_bucket.state.arn}/bootstrap/*"]
  }

  statement {
    sid    = "DenyChangingStateKey"
    effect = "Deny"
    actions = [
      "kms:CancelKeyDeletion",
      "kms:CreateAlias",
      "kms:DeleteAlias",
      "kms:DisableKey",
      "kms:DisableKeyRotation",
      "kms:PutKeyPolicy",
      "kms:ScheduleKeyDeletion",
      "kms:UpdateAlias",
    ]
    resources = [
      aws_kms_key.state.arn,
      aws_kms_alias.state.arn,
    ]
  }

  statement {
    sid       = "DenyOrganizationAndAccountChanges"
    effect    = "Deny"
    actions   = ["organizations:*", "account:*"]
    resources = ["*"]
  }
}

resource "aws_iam_role_policy" "ci_apply_guard" {
  name   = "protect-ci-trust-root"
  role   = aws_iam_role.ci_apply.id
  policy = data.aws_iam_policy_document.ci_apply_guard.json
}
