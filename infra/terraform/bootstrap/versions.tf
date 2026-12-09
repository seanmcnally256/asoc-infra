terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.75"
    }
  }

  # Stored in the bucket this stack creates (key bootstrap/terraform.tfstate).
  # The very first apply runs with local state and is then migrated with
  # `scripts/tf.sh bootstrap init -migrate-state`. See ADR-0003 and ADR-0007.
  backend "s3" {}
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
