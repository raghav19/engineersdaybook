---
status: accepted
---

# The gateway has a rate limit for each person

agentgateway counts the requests of each GitHub ID, and refuses a request above the limit. It uses its own local rate limit, with the GitHub ID from the login token as the key. The number is the same for each person, and it is in the manifest.

## Why

A hidden instruction or an error can put Claude in a loop. The limit makes the damage smaller and protects the GitHub API. With a count for each person, one busy agent does not block the others.

## Rejected

- **One limit for all persons.** One busy agent would then block each other person.
- **The global rate limit of agentgateway.** It needs one more service to keep the counts. That is useful only with more than one copy of the gateway.
- **Only the limit of GitHub.** It does not see the person, and it does not protect a different service.

## Consequences

- All sessions of a person share one count.
- The count is in the memory of the gateway. It starts again after a restart, and two copies of the gateway would each have their own count.
- The limit counts HTTP requests. One tool call can be more than one request, so the number must have space for that.
- The limit does not know a good call from a bad call. A few bad calls below the limit are still possible.
- The route to the Claude API has no login token. A limit there must use the GitHub ID from the SVID.

## What is not tested

The key for each person comes from the docs and an example of agentgateway v1.9.0. It did not run yet.
