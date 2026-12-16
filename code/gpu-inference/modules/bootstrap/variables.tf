variable "state_bucket" {
  type = string

  # The S3 rule for a bucket name: 3 to 63 characters.
  validation {
    condition     = length(var.state_bucket) >= 3 && length(var.state_bucket) <= 63
    error_message = "state_bucket must have 3 to 63 characters (S3 bucket name rule)."
  }

  # ADR 0017 allows only a-z, 0-9 and -. S3 also needs a letter or digit at each end.
  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]*[a-z0-9]$", var.state_bucket))
    error_message = "state_bucket can use only a-z, 0-9 and -, with a letter or digit at each end (ADR 0017, S3 rule)."
  }

  # ADR 0017: a global name is <project>-<what>.
  validation {
    condition     = startswith(var.state_bucket, "${lookup(var.tags, "Project", "")}-")
    error_message = "state_bucket must start with the Project tag and - (ADR 0017)."
  }
}

# The tags of every resource (default_tags). The root gives them and its provider adds Component (ADR 0018).
variable "tags" {
  type = map(string)

  # The root must give each of these keys.
  validation {
    condition     = alltrue([for key in ["Project", "ManagedBy", "Repo"] : contains(keys(var.tags), key)])
    error_message = "tags must have Project, ManagedBy and Repo (ADR 0018)."
  }

  # Project starts each AWS name (ADR 0017), so it must exist and use only name characters.
  validation {
    condition     = can(regex("^[a-z0-9-]+$", lookup(var.tags, "Project", "")))
    error_message = "tags must have Project, with only a-z, 0-9 and - (ADR 0017)."
  }
}
