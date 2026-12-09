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

variable "state_version_retention_days" {
  description = "Days to keep noncurrent versions of Terraform state files."
  type        = number
  default     = 90
}
