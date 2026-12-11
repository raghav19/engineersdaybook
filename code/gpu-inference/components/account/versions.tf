terraform {
  required_version = ">= 1.11"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
  # just init sets the bucket, the key and the region.
  backend "s3" {
    use_lockfile = true
  }
}

provider "aws" {
  region = var.state_region
  default_tags {
    tags = {
      Project   = var.project
      Component = "account"
      ManagedBy = "terraform"
      Repo      = var.repo
    }
  }
}
