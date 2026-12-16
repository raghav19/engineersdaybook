# One S3 bucket of kept data: the state bucket, later the weights bucket (ADR 0018).

resource "aws_s3_bucket" "bucket" {
  bucket = var.bucket
  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_s3_bucket_versioning" "bucket" {
  bucket = aws_s3_bucket.bucket.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "bucket" {
  bucket = aws_s3_bucket.bucket.id
  rule {
    id     = "expire-noncurrent-versions"
    status = "Enabled"
    filter {}
    # Each write keeps the old object as a noncurrent version.
    # S3 deletes a noncurrent version 90 days after a newer write. The current version stays.
    noncurrent_version_expiration {
      noncurrent_days = 90
    }
  }
  # A lifecycle rule for versions needs the versioning first.
  depends_on = [aws_s3_bucket_versioning.bucket]
}

resource "aws_s3_bucket_server_side_encryption_configuration" "bucket" {
  bucket = aws_s3_bucket.bucket.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_public_access_block" "bucket" {
  bucket                  = aws_s3_bucket.bucket.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_ownership_controls" "bucket" {
  bucket = aws_s3_bucket.bucket.id
  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

# The bucket policy denies each request that does not use TLS (HTTPS), also a request of an admin.
# So no object, for example a state with secrets, goes over the network as plain text.
# A Deny wins over each Allow.
resource "aws_s3_bucket_policy" "bucket" {
  bucket = aws_s3_bucket.bucket.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "DenyWithoutTLS"
      Effect    = "Deny"
      Principal = "*"
      Action    = "s3:*"
      Resource  = [aws_s3_bucket.bucket.arn, "${aws_s3_bucket.bucket.arn}/*"]
      Condition = { Bool = { "aws:SecureTransport" = "false" } }
    }]
  })
  # A policy before the public access block can fail as public.
  depends_on = [aws_s3_bucket_public_access_block.bucket]
}
