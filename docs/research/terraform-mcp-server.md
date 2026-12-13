# The Terraform MCP server in the agent sandbox

Question: How does the agent get `hashicorp/terraform-mcp-server` into the sandbox image? Which tools does it give with no HCP Terraform account? Which tools can change or delete something, and how does the config keep them out?

Source: read on 2026-12-13. `hashicorp/terraform-mcp-server` tag `v1.4.1` (commit `3781509a674482ca7e2821fab8159a25e3b29bdf`, published 2026-10-23) through the GitHub MCP tool: `README.md` and `pkg/toolsets/registry.go`. `https://releases.hashicorp.com/terraform-mcp-server/1.4.1/terraform-mcp-server_1.4.1_SHA256SUMS`. mise 2026.12.6 in the sandbox.

Related: [tfctl-cli-agent-harness](tfctl-cli-agent-harness.md): its "API schema search" row names the `registry` toolset of this server as the local option for providers and modules.

Evidence tags: **[src]** means a file of `hashicorp/terraform-mcp-server` at `v1.4.1`. **[measured]** means a command run in the agent sandbox on 2026-12-13. **[inference]** means my conclusion from the facts.

## Answer

1. Start the server with `terraform-mcp-server stdio --toolsets=registry`. It gives 9 tools that read the public Terraform registry. None of them needs a token or an HCP Terraform session. [src] `registry.go`, `README.md:139`
2. Each tool that can change or delete something is in the `terraform` toolset. Each of those needs an HCP Terraform session (`RequiresTFE`). The delete and run tools also need `ENABLE_TF_OPERATIONS=true`, which is `false` by default. With `--toolsets=registry`, the server registers none of them. [src] `registry.go`, `README.md:128`
3. mise installs the binary with the `http:` backend from `releases.hashicorp.com`, with a SHA256 checksum for each platform. [measured]

## The toolsets

| Toolset | Tools | Needs | Evidence |
|---|---|---|---|
| `registry` | `search_provider_docs`, `get_provider_details`, `get_latest_provider_version`, `get_provider_capabilities`, `search_modules`, `get_module_details`, `get_latest_module_version`, `search_policies`, `get_policy_details` | Nothing. "no TFE session needed". | [src] `registry.go` |
| `registry-private` | 4 tools for the private registry | An HCP Terraform session | [src] `registry.go` |
| `terraform` | Workspaces, runs, variables, teams, projects, state versions. For example `create_run`, `delete_workspace_safely`, `force_unlock_workspace`. | An HCP Terraform session. The delete, unlock and run-action tools also need `ENABLE_TF_OPERATIONS=true`. | [src] `registry.go` |

- `--toolsets` and `--tools` select the tools. The server does not accept both flags together. The toolsets are `registry`, `registry-private`, `terraform`, `all` and `default`. [src] `README.md:640-650`
- `TFE_TOKEN` is empty by default. [src] `README.md:106`
- The sandbox has no `TFE_TOKEN`, so the `terraform` toolset would register nothing here. The `--toolsets=registry` flag also keeps it out if a token appears later. [inference]

## The install

| Fact | Evidence |
|---|---|
| The GitHub release `v1.4.1` has no binary asset in the release data. The zips are on `releases.hashicorp.com`, one for each platform, with a `SHA256SUMS` file. | [src] the release, the `SHA256SUMS` file |
| SHA256 of the linux zips: amd64 `8b252645…481b`, arm64 `02bd809e…e662`. | [src] `SHA256SUMS` |
| mise `http:` with `checksum = "sha256:<sum>"` for each platform: a wrong sum stops the install and prints the actual sum. The right sum installs the binary. | [measured] `mise install http:terraform-mcp-server` with both sums |
| The binary prints `Version: 1.4.1`. It has the commands `stdio`, `streamable-http` and `completion`. `completion bash` writes a bash completion script. | [measured] |
| The sandbox cannot run a binary from `/tmp/agent`, because nono mounts it with `noexec`. The probe copied the binary to a folder that allows it to run. | [measured] |

## For this repo

- `.devcontainer/agent/tools/infra.toml` installs the binary. `configs/managed-mcp.json` starts it as `terraform`, with `stdio --toolsets=registry`. `allowedMcpServers` lists the same command. [repo]
- The tools call the public registry. `registry.terraform.io` is already in `policy/agent.yaml`. Not checked: whether a tool also calls another host. Check `/mcp` and the proxy log after the first start. [inference]
- The image needs a rebuild and a new pin before the agent has the server. [repo] `.devcontainer/README.md`
