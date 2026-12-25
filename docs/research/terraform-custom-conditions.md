# Terraform custom conditions for the gpu-inference components

Question: When does a Terraform `precondition`, `postcondition` or `check` block help the components of `code/gpu-inference/`? Where in the design does each kind fit? How do the mock tests prove that each condition works?

Source: read on 2026-12-13. https://developer.hashicorp.com/terraform/language/expressions/custom-conditions and https://developer.hashicorp.com/terraform/language/tests. The AWS facts come from `code/gpu-inference/docs/handoff/gpu-inference-phase1-review-2026-12-11.md`, "AWS facts of 2026-12-11".
Related: [terraform-module-minimal-validators](terraform-module-minimal-validators.md): uses `expect_failures = [var.<name>]` runs to prove each input validation of a module.

Related: [hashicorp-terraform-agent-skills](hashicorp-terraform-agent-skills.md): the mock tests of this repo use `mock_provider` with `command = plan`. A condition on a data source needs `override_data` in the same tests.
Related: [agent-harness-controls](agent-harness-controls.md): its `check` row agrees: a failed `check` assert is a warning only, and a `postcondition` blocks.
Related: [terraform-plan-spec-check-tools](terraform-plan-spec-check-tools.md): a `postcondition` can carry a spec value, but the spec then moves into the `.tf` files that the agent edits.
Related: [terraform-native-policy-tools](terraform-native-policy-tools.md): a test assert cannot read `lifecycle` or the backend block either.
Related: [opentofu-and-hcl-contract-tools](opentofu-and-hcl-contract-tools.md): OpenTofu has the same custom conditions and no policy engine of its own.

Evidence tags: **[doc]** means one of the two pages above. **[repo]** means a file in this repo on 2026-12-13. **[inference]** means my conclusion from the facts.

## Answer

1. Each kind has one job [doc]:
   - Input `validation` stops a bad input.
   - A `precondition` checks an assumption before Terraform makes the block.
   - A `postcondition` checks a guarantee after Terraform makes the resource or reads the data.
   - A `check` block watches an outside condition that can change. It only warns.
2. Use a condition only for a value that comes from AWS or from outside the code. A value that the HCL writes as a literal gets a mock-test assert. [inference]
3. A test proves a condition with `expect_failures` in a `command = plan` run. A failed condition that no run expects fails the test. [doc]

## The rules

| Rule | Evidence |
|---|---|
| Terraform checks preconditions when it makes the plan. It checks a postcondition after it plans and applies the resource. A value that is known only after the apply moves the check to the apply. | [doc] custom conditions |
| A failed postcondition stops each action that depends on the resource or data source. It does not undo an action that Terraform already took. | [doc] custom conditions |
| A failed precondition at apply stops the planned actions of its resource. | [doc] custom conditions |
| "Use preconditions for assumptions", "use postconditions for guarantees". Both tell later maintainers what the code expects and what it must keep. | [doc] custom conditions |
| A failed `check` assert is a warning, and the run goes on. `check` blocks "do not block operations". | [doc] custom conditions |
| The doc examples: a precondition that stops an AMI of the wrong architecture, a precondition on an output, a `check` block that watches a certificate. | [doc] custom conditions |
| `expect_failures` takes resources, data sources, `check` blocks, input variables and outputs. Only one object is reliable, except for `check` blocks. | [doc] tests |
| `expect_failures` applies only to custom conditions, and only in the operation of the `command` of the run. A plan-time failure in a `command = apply` run fails the run. The doc recommends `expect_failures` with `command = plan`. | [doc] tests |

## Where each kind fits in the design

| Component | Condition | Kind | Why |
|---|---|---|---|
| `network` | Each AZ ID in config offers t4g.nano (the access node) and g6e.xlarge (the GPU nodes). Data: `aws_ec2_instance_type_offerings` by AZ ID. | precondition on the subnets | t4g.nano is in each AZ except az3. g6e.xlarge is in az1, az2, az4 and az6. A wrong AZ in config fails at plan, before the VPC exists. [repo] handoff |
| `network` | The Elastic IP quota is 3 or more, one for each NAT gateway. Data: `aws_servicequotas_service_quota`. | precondition on the Elastic IPs | The quota is 5 today. Without the check, a low quota fails in the middle of an apply. Not checked: the quota code. [repo] handoff |
| `network` | The AMI of the access node is `arm64`, the same as t4g.nano. | precondition on the instance | The doc example, for an AMI of the wrong architecture. [doc] |
| `cluster` | The subnets and the VPC that `network` made exist: for example 3 private subnets with the right tag. | postcondition on the data sources | `cluster` runs after `network` in `up` (ADR 0015). If `network` is missing, the plan stops with a clear message, not with an EKS error. Only if `cluster` finds the subnets by data source, which is not decided yet. [inference] |
| `cluster` | The instance type of the system node is `arm64`, the same as `AL2023_ARM_64_STANDARD` (ADR 0014). Data: `aws_ec2_instance_type`. | precondition on the node group | A mismatch fails only after minutes of node group creation. [inference] |
| `cluster` | The G and VT vCPU quota is 48 or more (g6e.12xlarge, plan "1M context"). | `check` block | The quota is 0 today. Karpenter makes the GPU nodes, not Terraform, so the cluster must not stop. A warning on each plan is enough. [repo] handoff, plan.md |
| `network`, `account` | `TF_VAR_client_ip` is one IP, and `TF_VAR_budget_email` is an email. | input `validation` | Both come from the host, not from `config/` (ADR 0016). [inference] |

Kept data uses `prevent_destroy`, not a condition (ADR 0003). A literal in the HCL, such as `IMMUTABLE` on an ECR repo or the route of each private route table, gets a mock-test assert. [inference]

## The tests of a condition

- Each data source with a condition needs `override_data` with good values in each test file. A mock provider gives random values, so the condition fails in each run without it. [inference]
- Each condition gets one run with bad values (`override_data` or `variables`), `command = plan` and `expect_failures = [<the object>]`. [doc]
- A postcondition on a value that AWS computes is unknown at plan. Its run needs `command = apply`. Mocks work with `command = apply` ([hashicorp-terraform-agent-skills](hashicorp-terraform-agent-skills.md)). [inference]
- Not built: a hook that stops when a condition has no `expect_failures` run. A script with the `python-hcl2` parser (a PEP 723 dependency) can list both sides. [inference]
