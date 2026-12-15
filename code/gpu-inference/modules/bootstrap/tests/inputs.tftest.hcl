# The input validations of variables.tf: each bad value must stop the plan. The mock provider makes no AWS call.

mock_provider "aws" {}

# The mock provider gives random values. The bucket gets the values of the real bucket (ADR 0018).
override_resource {
  target = aws_s3_bucket.state
  values = {
    id  = "gpu-inference-nonprod-tfstate"
    arn = "arn:aws:s3:::gpu-inference-nonprod-tfstate"
  }
}

# Good values. Each run below changes one of them.
variables {
  state_bucket = "gpu-inference-nonprod-tfstate"
  tags         = { Project = "gpu-inference", ManagedBy = "terraform", Repo = "raghav19/engineersdaybook" }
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

# S3 allows 3 to 63 characters in a bucket name.
run "bucket_name_under_3_characters_fails" {
  command = plan
  variables {
    state_bucket = "ab"
  }
  expect_failures = [var.state_bucket]
}

run "bucket_name_over_63_characters_fails" {
  command = plan
  variables {
    state_bucket = "gpu-inference-tfstate-012345678901234567890123456789012345678901"
  }
  expect_failures = [var.state_bucket]
}

run "bucket_name_of_63_characters_passes" {
  command = plan
  variables {
    state_bucket = "gpu-inference-tfstate-01234567890123456789012345678901234567890"
  }
}

# S3: a bucket name starts and ends with a letter or a digit.
run "bucket_name_ends_with_hyphen_fails" {
  command = plan
  variables {
    state_bucket = "gpu-inference-tfstate-"
  }
  expect_failures = [var.state_bucket]
}

# ADR 0017: a bootstrap name is <project>-<account>-<what>.
run "bucket_name_without_project_fails" {
  command = plan
  variables {
    state_bucket = "other-tfstate"
  }
  expect_failures = [var.state_bucket]
}

run "project_tag_missing_fails" {
  command = plan
  variables {
    tags = { ManagedBy = "terraform", Repo = "raghav19/engineersdaybook" }
  }
  expect_failures = [var.tags]
}

run "project_tag_with_capitals_fails" {
  command = plan
  variables {
    tags = { Project = "GPU-Inference", ManagedBy = "terraform", Repo = "raghav19/engineersdaybook" }
  }
  expect_failures = [var.tags]
}

# The root gives each of these keys (ADR 0018).
run "required_tag_missing_fails" {
  command = plan
  variables {
    tags = { Project = "gpu-inference", ManagedBy = "terraform" }
  }
  expect_failures = [var.tags]
}
