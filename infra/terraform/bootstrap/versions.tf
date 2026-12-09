terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.75"
    }
  }

  # Local state on purpose: this stack creates the bucket every other stack
  # stores its state in. It holds one bucket whose name is deterministic, so
  # lost local state is recovered with `terraform import`. See ADR-0003.
}

provider "aws" {
  region = var.region

  default_tags {
    tags = {
      Project          = var.project
      Stack            = "bootstrap"
      ManagedBy        = "terraform"
      Repository       = "secops-cluster"
      "asoc:protected" = "true"
    }
  }
}
