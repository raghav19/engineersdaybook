---
status: accepted
---

# The audit log is an immutable store, and a rule keeps tokens out of it

Fluent Bit sends the logs of agentgateway, Kubernetes, Dex, SPIRE and OpenBao to an S3 bucket. S3 Object Lock keeps each log for 90 days, and a lifecycle rule then deletes it. The bucket is only for this project, in the AWS account `dev` and the region `us-east-1`.

Object Lock starts in the mode `governance`, so an admin can delete bad test data. It changes to the mode `compliance` after the tests pass. Then nobody can change or delete a log before its 90 days end, also not the root user of the account.

## No token in the log

A fixed rule in the access log policy of agentgateway decides what goes in the log. No agent and no model decides it.

- **Only listed facts:** the person, the tool, the path, the status and the reason of a refusal.
- **Never** a header, a body, the arguments of a tool or its result.
- **Without** the error text of the server and the session ID of MCP.
- **Text that looks like a token becomes `<token>`** in each field that the caller writes: the path, the method, and the names of the tool, the resource and the prompt.
- **The log level stays `info`.** The rule covers only the access log, and the level `trace` writes tokens in other lines.

A hook refuses a manifest that adds a header, a raw token or the arguments to the log, or that changes the log level. A test sends fake tokens and looks for them in the log of each part. It must pass before the mode `compliance`.

## Why

An audit log must be out of reach of the thing that it audits. The laptop runs Claude, and its owner can change each file there. In an immutable store, a token in the log would also stay for 90 days. So the two decisions belong together.

## Rejected

- **A folder on the laptop.** It is simpler, but the owner or a program with root can change or delete a log.
- **The logs only in the cluster.** `cluster-down` deletes them.
- **Only the mode `governance`.** An admin with a special permission can still delete a log, so the store is not immutable.
- **Claude or a different model cleans the log.** It can miss a token, and a hidden instruction can change what it does.
- **Only a filter for text that looks like a token.** It misses a token with an unknown form. So the list of facts comes first, and the filter is the second wall.

## Consequences

- The project needs AWS, Terraform for the bucket, and a credential for Fluent Bit. This credential can only add files. It must not be a key that lives long.
- You cannot delete the bucket before the last log in it is 90 days old.
- A log is safe only after the upload. Root on the laptop can stop Fluent Bit, or change a log before that.
- The log does not show the error text of a server. It shows the error code.
- OpenBao runs outside the cluster, so its log needs its own way to Fluent Bit.
- No alert starts when the gateway refuses many calls.
- The rule covers only agentgateway. The other parts need their own setting. For example, the audit policy of Kubernetes must log a Secret with the level `Metadata`, which has no content.

## What was tested

agentgateway v1.9.0 ran on 2027-01-01 without a cluster, with fake tokens in 12 places. The [config and the results](https://github.com/raghav19/engineersdaybook/issues/878#issuecomment-8290205471) are in the issue.

| Config | Tokens in the log |
|---|---|
| The default | From each field that the caller writes, and from the error text |
| The rule | None |
| A shorter version of the rule, with the log level `trace` | Also from the SVID and the arguments |

With the rule, the log still shows the person, the tool and the reason of a refusal.

## What is not tested

- The same rule as an `AgentgatewayPolicy` in Kubernetes. Only the schema check passed.
- The route to the Claude API.
- The way from Fluent Bit to S3, and its credential.
- The logs of Dex, SPIRE and Kubernetes with a fake token.
