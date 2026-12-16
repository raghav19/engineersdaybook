# A sample module for the tests of spec-validate.sh and code-validate.sh. It makes no AWS call: the tests use a mock provider.
resource "aws_s3_bucket_ownership_controls" "bucket" {
  bucket = var.name
  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}
