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
  description = "VPC CIDR."
  type        = string
  default     = "10.42.0.0/24"
}

variable "instance_type" {
  description = "Node instance type (amd64, 16 GB recommended)."
  type        = string
  default     = "t3a.xlarge"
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
