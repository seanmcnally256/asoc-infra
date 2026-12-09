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
      "lab:project"    = var.name_prefix
      "lab:stack"      = "foundation"
      "lab:protected"  = "true"
      "lab:managed-by" = "terraform"
    }
  }
}
