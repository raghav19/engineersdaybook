# The change preview: what the spec of the PR does to the spec of main (ADR 0019).
# lib/hooks/spec-validate.sh runs it when spec.yaml exists at the base commit.

# The mock writes the state of main. The real provider reads it in run "spec".
# Fixed values: a random value can fail the real provider, and it changes the plan text.
# The names must equal bucket in tests/terraform.tfvars.
mock_provider "aws" {
  alias = "fake"

  mock_resource "aws_s3_bucket" {
    defaults = {
      id                          = "gpu-inference-dev-tfstate"
      region                      = "us-east-1"
      arn                         = "arn:aws:s3:::gpu-inference-dev-tfstate"
      bucket_domain_name          = "gpu-inference-dev-tfstate.s3.amazonaws.com"
      bucket_regional_domain_name = "gpu-inference-dev-tfstate.s3.us-east-1.amazonaws.com"
      bucket_region               = "us-east-1"
      bucket_namespace            = "global"
      bucket_prefix               = ""
      acceleration_status         = ""
      acl                         = ""
      hosted_zone_id              = "Z3AQBSTGFYJSTF"
      policy                      = ""
      request_payer               = "BucketOwner"
      website_domain              = ""
      website_endpoint            = ""
    }
  }
  mock_resource "aws_s3_bucket_versioning" {
    defaults = {
      id     = "gpu-inference-dev-tfstate"
      region = "us-east-1"
      versioning_configuration = {
        mfa_delete = "Disabled"
      }
    }
  }
  mock_resource "aws_s3_bucket_lifecycle_configuration" {
    defaults = {
      id                                     = "gpu-inference-dev-tfstate"
      region                                 = "us-east-1"
      expected_bucket_owner                  = ""
      transition_default_minimum_object_size = "all_storage_classes_128K"
      rule = {
        prefix = ""
        # null: with 0, each update of the rule shows these as (known after apply).
        filter = {
          prefix                   = ""
          object_size_greater_than = null
          object_size_less_than    = null
        }
      }
    }
  }
  mock_resource "aws_s3_bucket_server_side_encryption_configuration" {
    defaults = {
      id     = "gpu-inference-dev-tfstate"
      region = "us-east-1"
      rule = {
        apply_server_side_encryption_by_default = {
          kms_master_key_id = ""
        }
      }
    }
  }
  mock_resource "aws_s3_bucket_public_access_block" {
    defaults = {
      id     = "gpu-inference-dev-tfstate"
      region = "us-east-1"
    }
  }
  mock_resource "aws_s3_bucket_ownership_controls" {
    defaults = {
      id     = "gpu-inference-dev-tfstate"
      region = "us-east-1"
    }
  }
  mock_resource "aws_s3_bucket_policy" {
    defaults = {
      id     = "gpu-inference-dev-tfstate"
      region = "us-east-1"
    }
  }
}

# The real provider knows which change forces a replace. Fake keys and no refresh: no AWS call.
provider "aws" {
  region                      = "us-east-1"
  access_key                  = "mock"
  secret_key                  = "mock"
  skip_credentials_validation = true
  skip_requesting_account_id  = true
  skip_metadata_api_check     = true
}

# A mock apply of the spec of main. spec-validate.sh makes tests/base/ from the base commit.
run "base" {
  command = apply
  providers = {
    aws = aws.fake
  }
  module {
    source = "./tests/base"
  }
  state_key = "end_state"
}

# A plan of the spec of the PR against the state of main.
run "spec" {
  command = plan
  module {
    source = "./tests/spec"
  }
  state_key = "end_state"
  plan_options {
    refresh = false
  }
}
