# Diagrams

`agent-guardrails.drawio` is the source of each picture. It has one page for each. After an edit, run `just diagram-export` on it from the root of the repo. Git keeps only the PNG of each page, because a PNG looks the same in each viewer.

| Page | Shows |
|---|---|
| `system` | The main parts, without steps |
| `onboarding` | The flow of the admin: a new user gets access |
| `session` | The flow of the user: the sign-in, the renewal of the ID token and each tool call |

The logos come from the CNCF artwork repo, Simple Icons, and the repos of agentgateway, nono and OpenBao. They belong to their owners.
