# The test values of this module: the values of the state bucket (ADR 0018). The owner approves each change.
# terraform test loads this file by itself. Only fake or public values: a secret gets a fake value (ADR 0019).
bucket = "gpu-inference-dev-tfstate"
tags = {
  Project   = "gpu-inference"
  ManagedBy = "terraform"
  Repo      = "raghav19/engineersdaybook"
}
