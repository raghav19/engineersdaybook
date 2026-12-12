# A GitHub App identity for the sandbox agent

Question: The sandbox agent uses the GitHub identity of the owner today. The proxy swaps the placeholder `sandbox-placeholder-GH_TOKEN` for the owner token. The owner wants a new GitHub App for the agent: Contents RW, Pull requests RW, Issues RW, Metadata R, installed only on `raghav19/engineersdaybook`. Then the app bot is the author of each agent PR, and the owner can be a required reviewer. How do we put the app token into the sandbox? Can iron-proxy mint the token? Does the remote GitHub MCP server accept it? Does git accept it? Which commit email gives the bot as author? Is a machine user with a fine-grained PAT a better fit?

Source: read on 2026-12-12. iron-proxy at tags `v0.61.0` (the pin of `.devcontainer/compose.yaml`) and `v0.64.0` (the latest release, 2026-12-10): `internal/transform/secrets/resolver.go`, `secrets.go`, `internal/transform/oauth/oauth.go`, `grant.go`, and the release notes of v0.62.0 to v0.64.0. `golang.org/x/oauth2` `jwt/jwt.go` (master). `github/docs` at `9fb65586`: the GitHub App authentication pages, the reusables `generate-installation-access-token`, `ghs-stateless-token-format` and `bearer-vs-token`, `managing-your-personal-access-tokens.md` and `github-terms-of-service.md`. `github/github-mcp-server` at `v2.3.0` (2026-11-24): `docs/github-app-auth.md`, `docs/scope-filtering.md`, `docs/remote-server.md`, `cmd/github-mcp-server/main.go`, `pkg/utils/token.go`. Discussion #1802 and issue #4002 of `github/github-mcp-server`. `actions/create-github-app-token` `README.md` and `action.yml` at `v3.4.0`. `Link-/gh-token` `README.md` at `v2.0.10`. The repo files `.devcontainer/compose.yaml`, `.devcontainer/policy/agent.yaml`, `.devcontainer/init.sh`, `.devcontainer/configs/managed-settings.json` and `justfile` at `main` `dd81104b`.

Evidence tags: **[primary]** means the docs, source or release page of the project. **[issue]** means a GitHub issue or discussion. A maintainer post is marked so. **[repo]** means a file in this repo. **[inference]** means my conclusion from the facts above it. **[unverified]** means I did not read it in a primary source and did not test it.

## Answer

1. **iron-proxy cannot mint a GitHub App token.** v0.64.0 has no GitHub App source or transform. Its `oauth_token` transform has a `jwt_bearer` grant, but that grant sends the RFC 7523 form request and reads `access_token`. GitHub wants the JWT in the `Authorization` header and returns `token`. So the grant does not fit.
2. **The plainest way is a host job and the `file` source.** A host job mints an installation token every 30 minutes and writes it to `$XDG_RUNTIME_DIR/sandbox-secrets/GH_TOKEN` (temporary file, then `mv`). The proxy rule for `GH_TOKEN` gets `ttl: 5m`, so the proxy reads the file again with no reload. This is the same pattern as `just aws-creds`. The private key stays on the host. The proxy sees only the 1-hour token.
3. **The remote GitHub MCP server accepts an installation token**, with one loss: it does not give `get_me` and the other "context" tools to a server-to-server token. The tools for repositories, issues and pull requests stay.
4. **git needs no change.** The username stays `x-access-token`. The proxy decodes the Basic header, swaps the placeholder and encodes it again. It does this for any token value.
5. **Commit author:** `<bot-user-id>+<app-slug>[bot]@users.noreply.github.com`. The number is the user ID of the bot user, not the app ID. Set it in `GIT_AUTHOR_*` and `GIT_COMMITTER_*` of `compose.yaml`. The PR author is the token identity in all cases.
6. **Use the App, not a machine user.** GitHub docs say that a fine-grained PAT does not work "to contribute to repositories where the user is an outside or repository collaborator". A machine user on a personal repository is such a collaborator. So the machine user needs a classic PAT.

## Outcome

PR #648 (merged 2026-12-12) did the recommended wiring, with three changes:

- The private key is in Bitwarden (`GH_APP_AGENT_PRIVATE_KEY`), not in `systemd-creds`. `gh-app-token.sh` reads it on the host with `bws` and keeps it in memory. Only the token goes into the secrets folder. [repo] `.devcontainer/gh-app-token.sh`
- A script, not a `just` recipe. `init.sh` runs it at start. A transient timer of `systemd-run --on-calendar='*:0/30'` runs it again, so there is no unit file. [repo] `.devcontainer/init.sh`
- The app name is `engineersdaybook-agent`, and the bot user ID is 368294065. [repo] `.devcontainer/compose.yaml`

Live test in the new sandbox on 2026-12-12 [measured]:

- `git var GIT_AUTHOR_IDENT` starts with `engineersdaybook-agent[bot]`.
- `mcp__github__list_pull_requests` on `https://api.githubcopilot.com/mcp/` returns the open PRs with the app token. This answers the first open question.

## 1. iron-proxy

| Claim | Source |
|---|---|
| The compose file pins `docker.io/ironsh/iron-proxy:0.61.0`. The latest release is v0.64.0 (2026-12-10). v0.62.0 to v0.64.0 add MCP and tunnel fixes, a Google Secret Manager source (`gcp_sm`) and GCP impersonation. None adds a GitHub source. | [repo] `.devcontainer/compose.yaml`. [primary] https://github.com/ironsh/iron-proxy/releases |
| The source types at v0.64.0: `env`, `file`, `control_plane`, `aws_sm`, `aws_ssm`, `gcp_sm`, `vault_kv`, `1password`, `1password_connect`, `tenant_token`. There is no `exec` or command source. | [primary] https://github.com/ironsh/iron-proxy/blob/v0.64.0/internal/transform/secrets/secrets.go , `defaultRegistry` |
| The transform folders at v0.64.0: `allowlist`, `annotate`, `awsauth`, `bodycapture`, `gcpauth`, `gcpidtoken`, `gcpjwt`, `grpc`, `headerallowlist`, `hmacsign`, `judge`, `oauth`, `secrets`. A code search for `github_app`, `installation` and `access_tokens` in the repo found nothing. | [primary] https://github.com/ironsh/iron-proxy/tree/v0.64.0/internal/transform . [primary] GitHub code search |
| `oauth_token` grants: `refresh_token`, `client_credentials`, `password`, `jwt_bearer`. It injects `Authorization: Bearer <token>` by default. `jwt_bearer` uses `golang.org/x/oauth2/jwt`. | [primary] `internal/transform/oauth/oauth.go` and `grant.go` at v0.64.0 |
| `x/oauth2/jwt` sends `PostForm(TokenURL)` with `grant_type` and `assertion`, and reads `access_token` from the JSON. | [primary] https://github.com/golang/oauth2/blob/master/jwt/jwt.go |
| GitHub wants `POST /app/installations/INSTALLATION_ID/access_tokens` with the JWT in the `Authorization: Bearer` header. | [primary] `data/reusables/apps/generate-installation-access-token.md` |
| So `jwt_bearer` cannot get a GitHub installation token. | [inference] |
| `file` source fields: `path` (required), `ttl`, `failure_ttl`. `ttl` uses Go `time.ParseDuration`, for example `5m`. An empty `ttl` keeps the value until the next start or `/v1/reload`. | [primary] `resolver.go` at v0.64.0, `fileConfig` and `parseTTL` |
| The value is "the exact file contents — no trimming". An empty file is an error. The comment says to rotate "atomically: write-temp + rename". | [primary] `resolver.go`, `fileBuilder` |
| After the `ttl` expires, the next request reads the file again. If the read fails, the proxy serves the old value and tries again after `ttl/2`. | [primary] `resolver.go`, `cachedValue.Get` |
| The `GH_TOKEN` rule in `agent.yaml` has no `ttl` today. `init.sh` writes `GH_TOKEN` from Bitwarden at each start. `just aws-creds` writes a file to the same folder with a temporary file and `mv`. | [repo] `.devcontainer/policy/agent.yaml`, `.devcontainer/init.sh`, `justfile` |

## 2. GitHub App installation tokens

| Claim | Source |
|---|---|
| "The installation access token will expire after 1 hour." | [primary] `authenticating-as-a-github-app-installation.md` and the reusable `generate-installation-access-token.md` |
| The JWT must use `RS256`. `exp` must be "no more than 10 minutes into the future". GitHub recommends `iat` 60 seconds in the past. `iss` is the client ID (recommended) or the app ID. | [primary] `generating-a-json-web-token-jwt-for-a-github-app.md` |
| The docs give a Bash example that signs the JWT with `openssl dgst -sha256 -sign`, with no other tool. | [primary] same page, "Example: Using Bash to generate a JWT" |
| The request body can take `repositories` or `repository_ids`, and `permissions`. The token cannot get more than the installation has. | [primary] `generate-installation-access-token.md` |
| For a JWT, "you must use `Authorization: Bearer`". | [primary] `data/reusables/getting-started/bearer-vs-token.md` |
| Since 2026-04-27, new installation tokens can have a stateless format `ghs_APPID_JWT`. Code that expects exactly 40 characters can break. | [primary] `data/reusables/apps/ghs-stateless-token-format.md` |
| The `gh` CLI has no command that mints an installation token. A code search for `access_tokens` in `cli/cli` found nothing. | [primary] GitHub code search. Not checked in the `gh` manual. |
| `Link-/gh-token` v2.0.10 (2026-03-25) is a `gh` extension and a standalone binary (Linux amd64 and arm64). `gh token generate --key <pem> --app-id <id> --installation-id <id>` prints JSON with `token` and `expires_at`. It is third-party, with one main maintainer. Its README shows no option to narrow repositories or permissions. | [primary] https://github.com/Link-/gh-token/blob/v2.0.10/README.md , release assets |
| `mise.toml` of this repo has no `gh`. `AGENTS.md` says that the owner runs `gh auth login` on the host before a session. | [repo]. Whether `gh` is on the host: [unverified] |
| The host has `openssl` (a prerequisite) and a systemd user manager. | [repo] `.devcontainer/README.md#prerequisites` |

## 3. The GitHub MCP server

| Claim | Source |
|---|---|
| The sandbox calls `https://api.githubcopilot.com/mcp/` with `Authorization: Bearer sandbox-placeholder-GH_TOKEN`. `managed-settings.json` allows `mcp__github__get_me`. | [repo] `.devcontainer/configs/managed-settings.json` |
| Maintainer announcement: "If you use the GitHub MCP on Actions for example, using the actions GITHUB_TOKEN, we no longer provide the get_me and other context tools on the remote server, as there is no user context." | [issue] maintainer post, https://github.com/github/github-mcp-server/discussions/1802 (2026-01-13) |
| Issue #4002 (open): with a `ghs_` token, the remote server initializes and lists the requested tools, but drops `get_team_members` with the rest of the `context` toolset. | [issue] https://github.com/github/github-mcp-server/issues/4002 |
| The server code knows the prefix `ghs_` as "Installation access token for a GitHub App". For `ghs_` tokens, scope filtering is off: "all tools shown, permissions based on app installation". | [primary] `pkg/utils/token.go` and `docs/scope-filtering.md` at v2.3.0 |
| The local stdio server can mint and refresh installation tokens itself (`--app-id`, `--app-installation-id`, `GITHUB_APP_PRIVATE_KEY_PATH`). "This authentication mode is not available for the `http` command." | [primary] `docs/github-app-auth.md` and `cmd/github-mcp-server/main.go` at v2.3.0 |
| The local stdio mode needs the private key inside the sandbox. That breaks the rule that the sandbox holds only placeholders. So keep the remote server. | [inference] [repo] `.devcontainer/policy/agent.yaml` header |
| The remote server calls the GitHub API from GitHub's side. The `api.github.com` rules of the proxy do not apply to those calls. The app permissions and the rulesets are the limit. | [inference] |

## 4. git over HTTPS

| Claim | Source |
|---|---|
| "use the installation access token as the HTTP password": `https://x-access-token:TOKEN@github.com/owner/repo.git`. The app needs the "Contents" permission. | [primary] `authenticating-as-a-github-app-installation.md` |
| The git credential helper of the sandbox gives `username=x-access-token` and `password=$GH_TOKEN` (the placeholder). | [repo] `.devcontainer/compose.yaml`, `GIT_CONFIG_VALUE_2` |
| For an `Authorization: Basic` header, the secrets transform decodes the base64 payload, replaces the placeholder and encodes it again. | [primary] `secrets.go` at v0.64.0, `decodeBasicAuth` and the replace function |
| So git works with a `ghs_` token with no change to the helper or the rule. The longer stateless format does not matter, because the swap is a string replace. | [inference] |
| An installation token needs the `workflows` permission to "update GitHub Actions workflow files". The planned permission set does not have it, so a push that changes `.github/workflows/` fails. | [primary] `action.yml` of `actions/create-github-app-token` v3.4.0, `permission-workflows`. The push failure is [unverified]. |

## 5. Commit author

| Claim | Source |
|---|---|
| The bot email is `<BOT USER ID>+<app-slug>[bot]@users.noreply.github.com`. "The `<BOT USER ID>` is the numeric user ID of the app's bot user, which can be found under `https://api.github.com/users/<app-slug>%5Bbot%5D`." | [primary] https://github.com/actions/create-github-app-token/blob/v3.4.0/README.md , "Configure Git CLI for an app's bot user" |
| The example of that README gets the ID with `gh api "/users/<app-slug>[bot]" --jq .id`. | [primary] same README |
| The sandbox sets `GIT_AUTHOR_NAME: agent` and `GIT_AUTHOR_EMAIL: agent@localhost` (and the same for the committer). GitHub links no account to that email. | [repo] `.devcontainer/compose.yaml`. The link: [inference] |
| The commit author does not change the PR author. The token that creates the PR sets the PR author. | [inference] from section 2: "API requests made by an app installation are attributed to the app" ([primary] `authenticating-as-a-github-app-installation.md`) |

## 6. Machine user with a fine-grained PAT

| Claim | Source |
|---|---|
| A fine-grained PAT has a gap: "Using fine-grained personal access token to contribute to repositories where the user is an outside or repository collaborator." | [primary] `managing-your-personal-access-tokens.md`, "Fine-grained personal access tokens limitations" |
| "Each token is limited to access resources owned by a single user or organization." | [primary] same page |
| A machine user on `raghav19/engineersdaybook` is a repository collaborator. So a fine-grained PAT of that user does not fit. The user needs a classic PAT. Its `repo` scope reaches every repository that the user can reach. | [inference] |
| ToS: "A machine account is used exclusively for performing automated tasks." A human sets it up, gives a valid email and "is ultimately responsible for the machine's actions". "You may maintain no more than one free machine account in addition to your free Personal Account." | [primary] `content/site-policy/github-terms/github-terms-of-service.md`, B. Account Terms |
| A PAT lives for days (default 30, at most 366, or no expiry). The machine user avoids problem 1 (no minting job). With a classic PAT it also avoids problem 3 (`get_me` works). | [primary] `managing-your-personal-access-tokens.md`, `expires_in`. The rest: [inference] |

## Recommended wiring

GitHub side:

1. Create the app. Permissions: Contents RW, Pull requests RW, Issues RW, Metadata R. Add Workflows RW only if the agent must change `.github/workflows/`. No webhook. Install it only on `raghav19/engineersdaybook`. Note the client ID and the installation ID. Make a private key.
2. Get the bot user ID: `gh api '/users/<app-slug>[bot]' --jq .id`.
3. Add `CODEOWNERS` with `* @raghav19`. Add a ruleset on `main`: pull request required, 1 approval, review from Code Owners. Do not put the app in the bypass list. [unverified]: the exact ruleset fields.

Host side:

4. Keep the private key encrypted with `systemd-creds --user`, as for `bws-token`. Do not put it in Bitwarden or in the secrets folder, because the proxy can read that folder.
5. Add a `just` recipe like `aws-creds`. It signs a JWT with the Bash example of the GitHub docs (only `openssl`), calls `POST /app/installations/<id>/access_tokens` with `curl`, takes `.token` with `jq -r`, and writes `GH_TOKEN.new`, then `mv` to `GH_TOKEN`. The alternative with no own script is `gh token generate` from `Link-/gh-token`, but that is third-party code that reads the key.
6. Run the recipe from `init.sh` at start, in place of the Bitwarden value (remove `GH_TOKEN` from `names`). Run it every 30 minutes from a systemd user timer. The recipe stops when the secrets folder does not exist.

Proxy config:

7. In `agent.yaml`, change the source to `{type: file, path: /run/secrets/GH_TOKEN, ttl: 5m}`. The rules and `match_headers` stay. The worst case is a token that is 35 minutes old, so 25 minutes stay before it expires.

MCP and git config:

8. `managed-settings.json` stays. Remove `mcp__github__get_me` from the allow list, because the remote server does not offer it for a `ghs_` token.
9. In `compose.yaml`, set `GIT_AUTHOR_NAME` and `GIT_COMMITTER_NAME` to `<app-slug>[bot]`, and the two emails to `<bot-user-id>+<app-slug>[bot]@users.noreply.github.com`. The credential helper stays.

Side effect: the owner's shell in the sandbox uses the same placeholder. So the owner's own pushes and PRs from the sandbox also come from the bot. [repo] `.devcontainer/README.md` says that the agent holds the same placeholder tokens as the owner shell.

## Open questions

- Answered in Outcome: the remote MCP server accepts the `ghs_` token for `list_pull_requests`.
- I did not check if the remote MCP server or the REST API accepts the long stateless `ghs_APPID_JWT` format everywhere. The prefix is the same, so I expect it works [inference].
- I did not check if `gh` is on the host.
- I did not check the ruleset fields, and if the owner as repository admin must also be kept out of the bypass list.
- I did not check if GitHub links an unsigned local commit with the bot email to the bot account. I did not check how GitHub shows the signature status of that commit.
- No primary source states how often a host job must run. The 30-minute timer and the `5m` ttl come from the 1-hour lifetime [inference].
