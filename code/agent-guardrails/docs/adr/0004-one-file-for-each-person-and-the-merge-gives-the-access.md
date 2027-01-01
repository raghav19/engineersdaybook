---
status: accepted
---

# Each person has one file in Git, and the merge gives the access

The file `users/<GitHub ID>.yaml` lists the tools of one person for each service, in `grants`. A workflow gets the ID from GitHub, writes the file and opens a pull request. The merge is the approval. The person signs in and picks nothing.

Two sides apply the file after the merge:

- **Flux** makes the rules in the gateway.
- **`just grants-apply`** on the laptop writes the GitHub rights of the person to OpenBao. It calculates them from the tools and the map `openbao/tool-permissions.yaml`.

The command and its trigger are separate. A systemd timer on the laptop starts the command now. GitHub Actions can start the same command when it can reach OpenBao.

## Why

One file shows all that a person can do, and Git shows who approved it. The GitHub rights come from the tools, so the two cannot disagree.

## Rejected

- **A second folder with sets of tools.** You then read two files to know what a person can do.
- **The GitHub rights in the file of the person.** The admin would write the same decision two times.
- **A separate reader and writer.** Agents do both kinds of work, so one list has the read tools and the write tools.
- **The person picks the tools at the login.** The approval would then not be in Git.
- **Flux writes the rights to OpenBao.** The cluster could then give itself more rights.
- **Only GitHub Actions starts the apply.** It cannot reach OpenBao on the laptop.

## Consequences

- All sessions of a person have the same rights.
- A tool that is not in the file does not work, also a new tool of the MCP server.
- When one side is late, a call can fail. A removed tool stops at the gateway first, and an old GitHub token keeps its rights for 1 hour or less.
- Each tool needs a line in the map. CI must refuse a tool with no line, and a permission set with no `permissions` field. Such a set gives all rights of the GitHub App.
- GitHub rights are wider than tools. For example, `issues: write` can also close an issue. So the rule in the gateway stays necessary.

## What is not tested

The template for the gateway rules ran offline on 2027-01-01 with two users. The Vault provider of Terraform with OpenBao and the GitHub plugin did not run yet.
