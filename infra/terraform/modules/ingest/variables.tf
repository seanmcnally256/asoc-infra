variable "name" {
  description = "Name prefix for the queue, rule and reader role."
  type        = string
}

variable "oidc_provider_arn" {
  description = "IAM OIDC provider for the cluster's service account tokens (workload-identity module)."
  type        = string
}

variable "oidc_issuer_host" {
  description = "Issuer host, without the scheme, used in the trust policy's condition keys."
  type        = string
}

variable "reader_service_account" {
  description = "The one service account allowed to assume the reader role, as <namespace>:<name>."
  type        = string
}

variable "message_retention_seconds" {
  description = "How long undelivered events wait in the queue (default 4 days)."
  type        = number
  default     = 345600
}
