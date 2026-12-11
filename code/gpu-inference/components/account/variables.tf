variable "state_bucket" {
  type = string
}

variable "state_region" {
  type = string
}

# The tags of every resource (default_tags), from config/tags.yaml. The provider adds Component.
variable "tags" {
  type = map(string)
}
