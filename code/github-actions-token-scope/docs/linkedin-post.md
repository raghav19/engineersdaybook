Upload `diagrams/token-scope.png` with the post.

GitHub masks a secret in the log. The mask can fail.

The GitHub docs say it plainly: "automatic redaction is not guaranteed."

The runner largely relies on an exact match of the value. A changed form of the value is not an exact match. The docs name two changed forms: Base64 and URL-encoded. Mask each changed form too.

Rules from the docs:
- Mask each sensitive value that is not a GitHub secret. Use `::add-mask::VALUE`. A value from a vault is such a value.
- Use one secret for each value. A JSON, XML or YAML blob makes a match less likely.
- Read the run log after a test. Check that the value does not show.

Then I tested where the token goes. This is my result. It is not a rule from the docs.

I used one dummy token, the same mask line and two jobs.
- Job 1 writes the token to `GITHUB_ENV`. The docs say all later steps in the job get it. A later step ran `printenv TOKEN | base64`. The mask did not hide the output.
- Job 2 writes the token to `GITHUB_OUTPUT`. A later step has no `TOKEN` variable. Only a step that names `steps.<id>.outputs.TOKEN` gets the value.

A step output does not stop every read. In March 2025, an attack on `tj-actions/changed-files` read secrets from the memory of the runner process. It printed them in the logs (CVE-2025-30066). A token with one repo, the least rights and an expiry date limits the damage.

Sources:
https://docs.github.com/en/actions/reference/security/secure-use
https://github.com/advisories/GHSA-mrrh-fwg8-r2c3

My demo workflow and notes:
https://github.com/raghav19/engineersdaybook/tree/main/code/github-actions-token-scope

#GitHubActions #DevSecOps #CICD
