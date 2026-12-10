variable "region" {
  description = "AWS region for the lab."
  type        = string
  default     = "us-east-1"
}

variable "project" {
  description = "Short project code: prefixes every resource name and sets the Project tag. Must match the foundation stack."
  type        = string
  default     = "asoc"
}

variable "availability_zone" {
  description = "Availability zone for the subnet and node."
  type        = string
  default     = "us-east-1a"
}

variable "vpc_cidr" {
  description = "VPC CIDR. Must not overlap the cluster's pod or service ranges (checked by the node module)."
  type        = string
  default     = "10.10.0.0/24"
}

variable "instance_type" {
  description = "Node instance type (amd64, 16 GB recommended)."
  type        = string
  default     = "t3a.xlarge"
}

variable "spot" {
  description = "Run the node on Spot capacity (about a third of the on-demand price; see docs/cost.md)."
  type        = bool
  default     = true
}

variable "cpu_credits" {
  description = "Burstable CPU credit mode: unlimited or standard."
  type        = string
  default     = "unlimited"
}

variable "root_volume_gb" {
  description = "Node root volume size in GB."
  type        = number
  default     = 100
}

variable "k3s_version" {
  description = "k3s release to install on the node."
  type        = string
  # renovate: datasource=github-releases depName=k3s-io/k3s
  default = "v1.37.3+k3s1"
}

variable "gitops_repository" {
  description = "Repository Flux syncs the cluster from (ADR-0009). Public, so the node needs no Git credentials."
  type        = string
  default     = "https://github.com/seanmcnally256/asoc-cluster"
}

variable "gitops_path" {
  description = "This cluster's directory in the GitOps repository."
  type        = string
  default     = "clusters/lab"
}

variable "sops_age_parameter" {
  description = "SecureString parameter holding the SOPS age private key (created by hand; ADR-0011)."
  type        = string
  default     = "/asoc/sops/age-key"
}
