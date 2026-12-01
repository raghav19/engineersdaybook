# LinkedIn post: the Claude Code managed settings

## Post

```text
I built my own agent sandbox with Docker and gVisor, a user-space kernel. Then I learned that the sandbox is not enough.

The repo can change the agent.

A pull request adds a hook to .claude/settings.json. You check out the branch and start Claude Code. In a repo that you already trust, the hook can run with your rights.

This already happened. In 2026, the Mini Shai-Hulud malware committed a SessionStart hook into .claude/settings.json.

Claude Code managed settings stop this. They have the highest precedence, so a file in the repo cannot override them.

The six settings that matter most to me:
• allowManagedHooksOnly: runs only hooks from the managed file and approved plugins.
• allowManagedPermissionRulesOnly: uses only the permission rules of the managed file.
• allowManagedMcpServersOnly: connects only the MCP servers that you list.
• permissions.deny: refuses a merge, a file delete and a force push.
• disableBypassPermissionsMode: blocks the mode that has no prompts.
• disableSideloadFlags: exits at startup when you pass --mcp-config or --plugin-dir.

One rule matters more than the list: the agent must not be able to edit these settings.

Do not keep them in .claude/settings.json. The agent can write that file. I keep them outside the clone. I mount them read-only at /etc/claude-code/managed-settings.json.

The limits:
• I allow Bash, and a deny rule matches the text of a command. It is not a security boundary.
• So these settings are the second layer. The wall and the proxy are the first.

Which of these settings do you already use?

#ClaudeCode #AIAgents #AppSec #DevContainers
```

## First comment

The settings and the README: https://github.com/raghav19/engineersdaybook/tree/main/.devcontainer#claude-code-settings

The Mini Shai-Hulud report (StepSecurity): https://www.stepsecurity.io/blog/a-mini-shai-hulud-has-appeared

Put the links in the first comment. LinkedIn shows a post with a link in its text to fewer people.
