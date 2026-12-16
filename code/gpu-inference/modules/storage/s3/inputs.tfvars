# One set of good input values: the values of the state bucket (ADR 0018).
# The spec-vs-code test plans the spec and the code with them (lib/hooks/code-validate.sh). The owner approves each change of this file.
bucket = "gpu-inference-dev-tfstate"
tags = {
  Project   = "gpu-inference"
  ManagedBy = "terraform"
  Repo      = "raghav19/engineersdaybook"
}
