variable "name" {
  description = "Name prefix for network resources."
  type        = string
}

variable "cidr_block" {
  description = "VPC CIDR. One small public subnet uses all of it."
  type        = string
  default     = "10.10.0.0/24"
}

variable "availability_zone" {
  description = "Availability zone for the single subnet."
  type        = string
}
