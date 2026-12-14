terraform {
  backend "s3" {
    use_lockfile = false
  }
}

resource "aws_s3_bucket" "state" {
  bucket = "b"
}
