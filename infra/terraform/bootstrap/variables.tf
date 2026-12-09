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

variable "github_subject_prefix" {
  description = <<-EOT
    Start of the GitHub OIDC "sub" claim for this repository. GitHub issues
    immutable subjects that include the numeric owner and repository IDs, so a
    renamed or re-created repository with the same name cannot assume the
    roles. Read it with: gh api repos/OWNER/REPO/actions/oidc/customization/sub
  EOT
  type        = string
  default     = "repo:seanmcnally256@277325047/secops-cluster@1489172425"
}

variable "github_apply_environment" {
  description = "GitHub environment that gates the apply role. Restricted to the main branch in the repository settings."
  type        = string
  default     = "aws"
}
