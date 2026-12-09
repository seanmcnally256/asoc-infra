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

variable "github_owner" {
  description = "GitHub account that owns the repository, as \"<login>@<numeric id>\" (gh api repos/OWNER/REPO --jq .owner.id)."
  type        = string
  default     = "seanmcnally256@277325047"
}

variable "github_repository_id" {
  description = <<-EOT
    Numeric ID of the repository CI runs in (gh api repos/OWNER/REPO --jq .id).
    The repository uses immutable OIDC subjects, which embed the owner and
    repository IDs. The trust pins the owner and the repository ID but not the
    repository name, so renaming the repository keeps CI working, while any
    other repository, even one re-created with the same name, cannot assume
    the roles.
  EOT
  type        = number
  default     = 1489172425
}

variable "github_apply_environment" {
  description = "GitHub environment that gates the apply role. Restricted to the main branch in the repository settings."
  type        = string
  default     = "aws"
}
