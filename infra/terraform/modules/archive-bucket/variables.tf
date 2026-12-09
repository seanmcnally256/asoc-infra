variable "name" {
  description = "Bucket name (globally unique)."
  type        = string
}

variable "account_id" {
  description = "AWS account whose CloudTrail logs land in this bucket."
  type        = string
}

variable "trail_arn" {
  description = "ARN of the only trail allowed to write to this bucket."
  type        = string
}

variable "kms_key_arn" {
  description = "KMS key used for default bucket encryption."
  type        = string
}

variable "retention_days" {
  description = "Object Lock governance retention, and the age at which logs expire."
  type        = number
  default     = 30
}
