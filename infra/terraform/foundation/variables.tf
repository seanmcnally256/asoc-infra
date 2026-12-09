variable "region" {
  description = "AWS region for the lab."
  type        = string
  default     = "us-east-1"
}

variable "name_prefix" {
  description = "Prefix for resource names and the lab:project tag."
  type        = string
  default     = "secops"
}

variable "alert_email" {
  description = "Email address that receives budget and cost alerts. Set it in terraform.tfvars (gitignored)."
  type        = string
  sensitive   = true
}

variable "monthly_budget_usd" {
  description = "Monthly AWS budget for the account, in USD."
  type        = number
  default     = 50
}

variable "archive_retention_days" {
  description = "Days CloudTrail logs are locked (governance mode) and kept in the archive bucket."
  type        = number
  default     = 30
}
