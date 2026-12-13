terraform {
  backend "s3" {
    use_lockfile = true
  }
}

resource "aws_s3_bucket" "state" {
  bucket = "b"
}
