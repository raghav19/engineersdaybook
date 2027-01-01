# Diagrams

`agent-guardrails.drawio` is the source of each picture. It has one page for each. After an edit, run `just diagram-export` on it from the root of the repo. Git keeps only the PNG of each page, because a PNG looks the same in each viewer.

| Page | Shows |
|---|---|
| `system` | The main parts, and the order of the steps from the access of a person to the log of a call |
| `onboarding` | The flow of the admin: a new user gets tools, an identity, and a permission set in OpenBao |
| `session` | The flow of the user: the sign-in, each tool call and the attestation of nono |

The logos come from the CNCF artwork repo, Simple Icons, and the repos of agentgateway, nono and OpenBao. They belong to their owners.
