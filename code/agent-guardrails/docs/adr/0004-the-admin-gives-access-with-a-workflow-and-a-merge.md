---
status: accepted
---

# The admin gives access with a workflow and a merge

Only an admin gives, changes or removes access. An admin is a person who can merge to `main`. Each step is a pull request on one file, `users/<GitHub ID>.yaml`. The file lists the tools of one person for each service, in `grants`.

| The admin wants to | The admin does |
|---|---|
| Add a person | Starts the workflow `onboard user` with the GitHub name. The workflow gets the ID from GitHub, writes the file with the default tools, and opens the pull request. |
| Change the tools | Changes `grants` in the file, in a pull request |
| Remove a person | Deletes the file, in a pull request |

For each pull request, CI checks the file. The admin checks the person and the tools, and merges. The merge is the approval. The person only signs in, and cannot ask for more tools at the login.

Two sides apply the file after the merge:

- **Flux** makes the rules in the gateway.
- **`just grants-apply`** writes the GitHub rights of the person to OpenBao. It calculates them from the tools and the map `openbao/tool-permissions.yaml`.

The goal is that a workflow after the merge also starts `just grants-apply`. GitHub Actions cannot reach OpenBao on the laptop, so a systemd timer starts the same command now.

## Why

The admin has one place for all access, and Git shows who approved each change. The workflow gets the ID, so the admin does not copy a number by hand. The GitHub rights come from the tools, so the two cannot disagree.

## Rejected

- **The person picks the tools at the login.** The admin would then not approve them, and Git would not show them.
- **The admin changes the gateway and OpenBao by hand.** The two can then disagree, and no record shows who approved the change.
- **A second folder with sets of tools.** The admin then reads two files to know what a person can do.
- **The GitHub rights in the file of the person.** The admin would write the same decision two times.
- **A separate reader and writer.** Agents do both kinds of work, so one list has the read tools and the write tools.
- **Flux writes the rights to OpenBao.** The cluster could then give itself more rights.

## Consequences

- The admin must check that the GitHub account is the correct person. CI cannot check this.
- All sessions of a person have the same rights.
- A tool that is not in the file does not work, also a new tool of the MCP server.
- When one side is late, a call can fail. A removed tool stops at the gateway first, and an old GitHub token keeps its rights for 1 hour or less.
- Each tool needs a line in the map. CI must refuse a tool with no line, and a permission set with no `permissions` field. Such a set gives all rights of the GitHub App.
- GitHub rights are wider than tools. For example, `issues: write` can also close an issue. So the rule in the gateway stays necessary.

## What is not tested

The template for the gateway rules ran offline on 2027-01-01 with two users. The workflow `onboard user` does not exist yet. The Vault provider of Terraform with OpenBao and the GitHub plugin did not run yet.
