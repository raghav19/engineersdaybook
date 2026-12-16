variable "name" {
  type = string

  # A sample house rule. A bad value in inputs.tfvars must stop code-validate.sh.
  validation {
    condition     = startswith(var.name, "sample-")
    error_message = "name must start with sample-."
  }
}
