# The input validations of variables.tf: each bad value must stop the plan. The mock provider makes no AWS call.

mock_provider "aws" {}

# A mock provider cannot import, so the imported bucket gets fixed values.
override_resource {
  target = aws_s3_bucket.state
  values = {
    id  = "gpu-inference-tfstate"
    arn = "arn:aws:s3:::gpu-inference-tfstate"
  }
}

# Good values. Each run below changes one of them.
variables {
  state_bucket = "gpu-inference-tfstate"
  state_region = "us-east-1"
  tags         = { Project = "gpu-inference" }
}

run "bucket_name_with_capitals_fails" {
  command = plan
  variables {
    state_bucket = "Gpu-Inference-tfstate"
  }
  expect_failures = [var.state_bucket]
}

run "bucket_name_with_underscore_fails" {
  command = plan
  variables {
    state_bucket = "gpu_inference_tfstate"
  }
  expect_failures = [var.state_bucket]
}

run "bucket_name_over_63_characters_fails" {
  command = plan
  variables {
    state_bucket = "gpu-inference-tfstate-0123456789-0123456789-0123456789-0123456789"
  }
  expect_failures = [var.state_bucket]
}

run "project_tag_missing_fails" {
  command = plan
  variables {
    tags = { ManagedBy = "terraform" }
  }
  expect_failures = [var.tags]
}

run "project_tag_with_capitals_fails" {
  command = plan
  variables {
    tags = { Project = "GPU-Inference" }
  }
  expect_failures = [var.tags]
}
