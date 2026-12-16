# GPU inference latency ladder

A lab on AWS EKS that serves an open-weight LLM with vLLM and lowers the time to first token one optimization at a time. Each optimization is one rung of the ladder. `just up` creates the lab and `just down` destroys it each day, to keep the cost low.

## Language

**TTFT (time to first token)**:
The time from the moment the client sends a request to the moment it gets the first output token. The main metric of the project.
_Avoid_: latency (too wide), response time

**TTFO (time to first output token)**:
The time from the request to the first token of the answer, after the thinking tokens. With thinking off, TTFO equals TTFT.
_Avoid_: time to answer

**Rung**:
One row of the ladder: a vLLM or gateway setting that adds to all the rows before it. Each rung is one Kustomize overlay `apps/vllm/overlays/rung-N`.
_Avoid_: step, level, experiment

**Ladder**:
The table of TTFT results for all rungs, one column for each context length.
_Avoid_: benchmark (the ladder is the result, the load client makes it)

**Load client**:
The program on your laptop that sends the test prompts of one rung through the NLB, and records TTFT, TTFO and the network floor.
_Avoid_: bench Job (the lab has no load Job in the cluster)

**Network floor**:
The TTFT of a 1-token prompt with `max_tokens: 1`. It is the part of TTFT that the internet and the gateway add. Each run records it.
_Avoid_: baseline (rung 1 is the baseline)

**Region code**:
The short form of a region that starts its AZ IDs: `use1` for `us-east-1`. Each regional name has it ([ADR 0017](docs/adr/0017-names-from-the-project-and-the-region-code.md)).
_Avoid_: region short name, region prefix

**Cold TTFT**:
The TTFT of a request to a pool with zero pods. It holds the full bring-up.
_Avoid_: cold start

**Shared prefix**:
The start of a prompt that many requests repeat: the system prompt, the tool definitions and the files. Prefix caching stores its KV cache once.
_Avoid_: system prompt (only one part of it), context

**Cache hit**:
A request whose prefix vLLM finds in its KV cache, in GPU memory or through LMCache in CPU RAM. Only the new tokens get a prefill.
_Avoid_: warm request

**Pre-warm**:
A Job that sends the shared prefix to each new vLLM pod before real traffic, so the first real request is a cache hit.
_Avoid_: warm-up (vLLM uses that word for CUDA graph capture)

**Bring-up**:
The time from a pending pod to a ready vLLM pod: node start, image pull and weight load. It is not part of TTFT.
_Avoid_: cold start (people use it for both bring-up and an uncached TTFT)

**Component**:
One part of the lab with its own Terraform state or its own OCI artifact. A Terraform component (`bootstrap`, `storage`, `network`, `cluster`) is a set of **Roots**, each with its own state. A Kustomize component is in `kubernetes/addons/` or `kubernetes/apps/`, and Flux applies it.
_Avoid_: stack, foundation, platform

**Module**:
A building block of Terraform code that makes one part, for example one S3 bucket, in `modules/<group>/<block>/`. More than one **Root** can call it. It holds the defaults that are the same in all **Environments**, the spec and the tests. A version has no default.
_Avoid_: component (a component is a set of roots, a module is one part)

**Root**:
A folder where Terraform runs, with its own state. It calls one or more **Modules** and gives the values as literals. The `bootstrap` root of an **Account** is in `accounts/<account>/bootstrap/`. All other roots are in `accounts/<account>/envs/<env>/<region>/<component>/`.
_Avoid_: stack, live folder, config

**Kept components**:
`bootstrap` and `storage`: the state bucket, the budget, the CI roles, the weights bucket, ECR and the API key secret. They stay when `down` runs.
_Avoid_: persistent stack

**Daily components**:
`network`, `cluster` and all that Flux applies. `up` creates them and `down` deletes them each day.
_Avoid_: daily stack

**Environment**:
One copy of the lab: `dev`, `preprod`, `perf` or `prod`. Its **Roots** are in `accounts/<account>/envs/<env>/`. Each name has the environment ([ADR 0017](docs/adr/0017-names-from-the-project-and-the-region-code.md)). The lab today is `dev`, in `us-east-1`.
_Avoid_: stage, tier

**Account**:
The AWS account that holds one or more **Environments**. Each account has one `bootstrap` **Root**, with the state bucket of the account. Your credentials select the account: `AWS_PROFILE` on the host, the OIDC role of the account in CI. The lab account is `dev`.
_Avoid_: environment (one account can hold more than one)

**Phase**:
One unit of work in the build plan, with its own branch, PR and exit check. A phase can take more than one day.
_Avoid_: day, sprint
