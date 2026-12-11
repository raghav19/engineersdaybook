variable "state_bucket" {
  type = string
}

variable "state_region" {
  type = string
}

variable "budget_limit_usd" {
  type = number
}

# Not in config/: the repo is public. Set TF_VAR_budget_email on the host.
variable "budget_email" {
  type      = string
  sensitive = true
}
