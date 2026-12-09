variable "name" {
  description = "Name prefix for the queue, rule and reader role."
  type        = string
}

variable "reader_principal_arn" {
  description = "IAM principal allowed to assume the reader role (the k3s node role)."
  type        = string
}

variable "message_retention_seconds" {
  description = "How long undelivered events wait in the queue (default 4 days)."
  type        = number
  default     = 345600
}
