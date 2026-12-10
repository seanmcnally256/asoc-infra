variable "name" {
  description = "Name of the node (Name tag, IAM role and alarm names)."
  type        = string
}

variable "subnet_id" {
  description = "Subnet to launch the node in."
  type        = string
}

variable "vpc_cidr" {
  description = "CIDR of the node's VPC; checked against the cluster's pod and service ranges."
  type        = string
}

variable "cluster_cidr" {
  description = "Pod network (k3s cluster-cidr). Must not overlap the VPC."
  type        = string
  default     = "10.42.0.0/16"
}

variable "service_cidr" {
  description = "Service network (k3s service-cidr). Must not overlap the VPC."
  type        = string
  default     = "10.43.0.0/16"
}

variable "security_group_ids" {
  description = "Security groups for the node."
  type        = list(string)
}

variable "instance_type" {
  description = "EC2 instance type (amd64)."
  type        = string
  default     = "t3a.xlarge"
}

variable "spot" {
  description = "Run the node on Spot capacity (persistent request; an interruption stops the node and Spot restarts it when capacity returns)."
  type        = bool
  default     = false
}

variable "cpu_credits" {
  description = "Burstable CPU credit mode: unlimited (never throttles, may bill surplus credits) or standard."
  type        = string
  default     = "unlimited"

  validation {
    condition     = contains(["unlimited", "standard"], var.cpu_credits)
    error_message = "cpu_credits must be \"unlimited\" or \"standard\"."
  }
}

variable "root_volume_gb" {
  description = "Size of the encrypted gp3 root volume, which also holds k3s data and PVCs."
  type        = number
  default     = 100
}

variable "k3s_version" {
  description = "k3s release to install, e.g. v1.37.3+k3s1."
  type        = string
}

variable "gitops_repository" {
  description = "Public Git repository Flux syncs the cluster from (HTTPS URL; no credentials)."
  type        = string
}

variable "gitops_branch" {
  description = "Branch of the GitOps repository to sync."
  type        = string
  default     = "main"
}

variable "gitops_path" {
  description = "Directory in the GitOps repository that holds this cluster's flux-system/."
  type        = string
}

variable "ami_ssm_parameter" {
  description = "Public SSM parameter that resolves to the AMI. The AMI is read at creation and then ignored, so a new image never replaces a running node."
  type        = string
  default     = "/aws/service/canonical/ubuntu/server/24.04/stable/current/amd64/hvm/ebs-gp3/ami-id"
}

variable "alarm_topic_arn" {
  description = "SNS topic notified when surplus CPU credits start being charged."
  type        = string
}

variable "oidc_issuer_url" {
  description = "Service account token issuer the API server signs as (workload-identity module)."
  type        = string
}

variable "oidc_bucket" {
  description = "Bucket that hosts the issuer's documents."
  type        = string
}

variable "oidc_jwks_key" {
  description = "Object key the node uploads the API server's signing keys to."
  type        = string
}

variable "oidc_jwks_object_arn" {
  description = "ARN of that object; the only thing the node may write to S3."
  type        = string
}

variable "sops_age_parameter" {
  description = "SecureString parameter holding the SOPS age private key. Created by hand, so the key never enters Terraform state."
  type        = string
  default     = "/asoc/sops/age-key"
}

variable "cluster_settings" {
  description = "Values Flux substitutes into manifests (ConfigMap flux-system/cluster-settings): identifiers that stay out of the public cluster repository. Not secrets."
  type        = map(string)
  default     = {}

  validation {
    condition     = alltrue([for k in keys(var.cluster_settings) : can(regex("^[a-z][a-z0-9_]*$", k))])
    error_message = "cluster_settings keys must be lower_snake_case (Flux substitution variable names)."
  }
}
