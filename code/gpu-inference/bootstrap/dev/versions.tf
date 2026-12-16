terraform {
  required_version = "~> 1.17.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
  # A backend block cannot use variables, so the root has all values as literals (ADR 0018).
  backend "s3" {
    bucket       = "gpu-inference-dev-tfstate"
    key          = "bootstrap.tfstate"
    region       = "us-east-1"
    use_lockfile = true
  }
}

provider "aws" {
  region = "us-east-1"
  default_tags {
    tags = merge(local.tags, { Component = "bootstrap" })
  }
}
