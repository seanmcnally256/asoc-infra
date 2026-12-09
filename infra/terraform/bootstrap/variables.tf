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

variable "state_version_retention_days" {
  description = "Days to keep noncurrent versions of Terraform state files."
  type        = number
  default     = 90
}

variable "github_repository" {
  description = "GitHub repository (owner/name) whose workflows may assume the CI roles."
  type        = string
  default     = "seanmcnally256/secops-cluster"
}

variable "github_apply_environment" {
  description = "GitHub environment that gates the apply role. Restricted to the main branch in the repository settings."
  type        = string
  default     = "aws"
}
