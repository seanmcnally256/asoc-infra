variable "region" {
  description = "AWS region for the lab."
  type        = string
  default     = "us-east-1"
}

variable "project" {
  description = "Short project code: prefixes every resource name and sets the Project tag."
  type        = string
  default     = "asoc"
}

variable "alert_email" {
  description = "Email address that receives budget and cost alerts. Set it in terraform.tfvars (gitignored)."
  type        = string
  sensitive   = true
}

variable "monthly_budget_usd" {
  description = "Monthly AWS budget for the account, in USD."
  type        = number
  default     = 100
}

variable "archive_retention_days" {
  description = "Days CloudTrail logs are locked (governance mode) and kept in the archive bucket."
  type        = number
  default     = 30
}
