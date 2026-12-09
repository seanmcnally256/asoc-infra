terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.75"
    }
  }

  # Partial config: bucket, key and region are passed by scripts/tf.sh init.
  backend "s3" {}
}

provider "aws" {
  region = var.region

  default_tags {
    tags = {
      Project          = var.project
      Stack            = "foundation"
      ManagedBy        = "terraform"
      Repository       = "secops-cluster"
      "asoc:protected" = "true"
    }
  }
}
