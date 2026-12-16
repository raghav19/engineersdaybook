# The bootstrap root of the dev account (ADR 0018).

# The tags of every resource of this root. The module checks them too.
locals {
  tags = {
    Project   = "gpu-inference"
    ManagedBy = "terraform"
    Repo      = "raghav19/engineersdaybook"
  }
}

# just bootstrap makes the empty bucket with the AWS CLI, so the S3 backend has a bucket from the start.
# Terraform then adopts the bucket. After the first apply, this block has no effect.
import {
  to = module.state.aws_s3_bucket.bucket
  id = "gpu-inference-dev-tfstate"
}

module "state" {
  source = "../../../modules/storage/s3"

  bucket = "gpu-inference-dev-tfstate"
  tags   = local.tags
}
