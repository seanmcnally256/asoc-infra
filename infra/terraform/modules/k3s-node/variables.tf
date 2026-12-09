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
