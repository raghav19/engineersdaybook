# Specs

A spec (`spec.yaml`) is the end state of one part of a project, as data. The owner approves it before the code exists. Then a checker compares the real state with it, and the agent changes the code until they match.

## Draft a spec

Each project with specs has its own steps. Read the steps of your project:

| Project | Steps |
|---|---|
| `code/gpu-inference`: the contract of a Terraform module | `code/gpu-inference/docs/agents/contract.md` |
| `code/agent-workload-identity`: the SPIRE agents of the host | `code/agent-workload-identity/docs/agents/specs.md` |

A project with no row has no spec flow. Ask the owner before you write its first spec.

The steps of each project follow these rules:

- Take each name from the primary source, at a pinned version: the registry page of the provider, or the proto of the API.
- Take each value from a decision in an ADR.
- Open one pull request with the spec and its ADR only. The owner reviews each spec entry against its ADR. The code comes in the next pull request.

## Change a spec

The agent does not change an approved spec or a file of a Terraform contract in a code pull request. Put the change and its ADR change in one pull request, with no code. The code comes in the next pull request, after this one merges. The CI step "check changes in their own pull request" in `.github/workflows/checks.yaml` fails a pull request that changes a contract file and code together.
