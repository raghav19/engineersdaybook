resource "aws_s3_bucket" "state" {
  bucket = "b"
  lifecycle {
    prevent_destroy = false
  }
}
