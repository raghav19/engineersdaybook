# The state bucket rules of docs/plan.md, Day 1. The mock provider makes no AWS call.

mock_provider "aws" {}

# The mock provider gives random values. The bucket gets the values of the real bucket (ADR 0018).
override_resource {
  target = aws_s3_bucket.state
  values = {
    id  = "gpu-inference-nonprod-tfstate"
    arn = "arn:aws:s3:::gpu-inference-nonprod-tfstate"
  }
}

variables {
  state_bucket = "gpu-inference-nonprod-tfstate"
  tags         = { Project = "gpu-inference", ManagedBy = "terraform", Repo = "raghav19/engineersdaybook" }
}

run "state_bucket_keeps_old_versions" {
  command = plan
  assert {
    condition     = aws_s3_bucket_versioning.state.versioning_configuration[0].status == "Enabled"
    error_message = "The state bucket must keep the old versions of the state (docs/plan.md, Day 1)."
  }
}

run "state_bucket_is_encrypted" {
  command = plan
  assert {
    condition     = one(aws_s3_bucket_server_side_encryption_configuration.state.rule).apply_server_side_encryption_by_default[0].sse_algorithm == "AES256"
    error_message = "The state bucket must use SSE-S3 (docs/plan.md, Day 1)."
  }
}

run "state_bucket_is_not_public" {
  command = plan
  assert {
    condition = alltrue([
      aws_s3_bucket_public_access_block.state.block_public_acls,
      aws_s3_bucket_public_access_block.state.block_public_policy,
      aws_s3_bucket_public_access_block.state.ignore_public_acls,
      aws_s3_bucket_public_access_block.state.restrict_public_buckets,
    ])
    error_message = "The state can hold secrets. All 4 Block Public Access settings must be true (docs/plan.md, Day 1)."
  }
  assert {
    condition     = aws_s3_bucket_ownership_controls.state.rule[0].object_ownership == "BucketOwnerEnforced"
    error_message = "The bucket owner must own each object, so that no ACL can give access (docs/plan.md, Day 1)."
  }
}

# The policy holds the bucket ARN, which is known only after apply.
run "policy_denies_requests_without_tls" {
  command = apply
  assert {
    condition     = jsondecode(aws_s3_bucket_policy.state.policy).Statement[0].Effect == "Deny"
    error_message = "The bucket policy must deny (docs/plan.md, Day 1)."
  }
  assert {
    condition     = jsondecode(aws_s3_bucket_policy.state.policy).Statement[0].Condition.Bool["aws:SecureTransport"] == "false"
    error_message = "The bucket policy must deny each request without TLS (docs/plan.md, Day 1)."
  }
}
