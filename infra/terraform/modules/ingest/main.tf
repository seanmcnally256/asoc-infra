# Hot path for live detection: CloudTrail -> EventBridge -> SQS.
# Vector (in the cluster) assumes the reader role with its own service account
# token (ADR-0011) to drain the queue.
#
# EventBridge only receives CloudTrail events while a trail is logging
# (foundation stack). Read-only management events (Get*, List*, Describe*,
# e.g. GetSecretValue) are opt-in via the rule state below.

data "aws_iam_policy_document" "eventbridge_sends" {
  for_each = {
    queue = aws_sqs_queue.events.arn
    dlq   = aws_sqs_queue.dlq.arn
  }

  statement {
    sid       = "EventBridgeSendsFromOurRule"
    actions   = ["sqs:SendMessage"]
    resources = [each.value]

    principals {
      type        = "Service"
      identifiers = ["events.amazonaws.com"]
    }

    condition {
      test     = "ArnEquals"
      variable = "aws:SourceArn"
      values   = [aws_cloudwatch_event_rule.cloudtrail.arn]
    }
  }

  statement {
    sid       = "DenyInsecureTransport"
    effect    = "Deny"
    actions   = ["sqs:*"]
    resources = [each.value]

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

# Events EventBridge could not deliver, and messages Vector failed to process
# five times, end up here for inspection.
resource "aws_sqs_queue" "dlq" {
  name                      = "${var.name}-events-dlq"
  sqs_managed_sse_enabled   = true
  message_retention_seconds = 1209600
}

resource "aws_sqs_queue" "events" {
  name                       = "${var.name}-events"
  sqs_managed_sse_enabled    = true
  message_retention_seconds  = var.message_retention_seconds
  visibility_timeout_seconds = 60
  receive_wait_time_seconds  = 20

  redrive_policy = jsonencode({
    deadLetterTargetArn = aws_sqs_queue.dlq.arn
    maxReceiveCount     = 5
  })
}

resource "aws_sqs_queue_policy" "events" {
  queue_url = aws_sqs_queue.events.id
  policy    = data.aws_iam_policy_document.eventbridge_sends["queue"].json
}

resource "aws_sqs_queue_policy" "dlq" {
  queue_url = aws_sqs_queue.dlq.id
  policy    = data.aws_iam_policy_document.eventbridge_sends["dlq"].json
}

resource "aws_cloudwatch_event_rule" "cloudtrail" {
  name        = "${var.name}-cloudtrail-to-events"
  description = "All CloudTrail management events (read and write) and console sign-ins to the ingest queue"
  state       = "ENABLED_WITH_ALL_CLOUDTRAIL_MANAGEMENT_EVENTS"

  event_pattern = jsonencode({
    "detail-type" = [
      "AWS API Call via CloudTrail",
      "AWS Console Sign In via CloudTrail",
    ]
  })
}

resource "aws_cloudwatch_event_target" "queue" {
  rule = aws_cloudwatch_event_rule.cloudtrail.name
  arn  = aws_sqs_queue.events.arn

  retry_policy {
    maximum_event_age_in_seconds = 3600
    maximum_retry_attempts       = 10
  }

  dead_letter_config {
    arn = aws_sqs_queue.dlq.arn
  }

  depends_on = [aws_sqs_queue_policy.events, aws_sqs_queue_policy.dlq]
}

# ---------------------------------------------------------------------------
# Reader role: receive and delete on the one queue, nothing else.
# Only one Kubernetes service account can assume it.
# ---------------------------------------------------------------------------

data "aws_iam_policy_document" "reader_trust" {
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [var.oidc_provider_arn]
    }

    condition {
      test     = "StringEquals"
      variable = "${var.oidc_issuer_host}:sub"
      values   = ["system:serviceaccount:${var.reader_service_account}"]
    }

    condition {
      test     = "StringEquals"
      variable = "${var.oidc_issuer_host}:aud"
      values   = ["sts.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "reader" {
  name                 = "${var.name}-ingest-reader"
  description          = "Drains the CloudTrail ingest queue (receive and delete only)"
  assume_role_policy   = data.aws_iam_policy_document.reader_trust.json
  max_session_duration = 3600
}

data "aws_iam_policy_document" "reader" {
  statement {
    sid = "DrainIngestQueue"
    actions = [
      "sqs:ReceiveMessage",
      "sqs:DeleteMessage",
      "sqs:ChangeMessageVisibility",
      "sqs:GetQueueAttributes",
    ]
    resources = [aws_sqs_queue.events.arn]
  }
}

resource "aws_iam_role_policy" "reader" {
  name   = "drain-ingest-queue"
  role   = aws_iam_role.reader.id
  policy = data.aws_iam_policy_document.reader.json
}
