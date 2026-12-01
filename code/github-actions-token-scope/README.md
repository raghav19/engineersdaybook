# Tokens in GitHub Actions: step output, not job env

A token in the job env goes to every later step of the job. A token in a step output goes only to the step that names it. A demo workflow and a diagram show the difference.

## Getting started

The demo workflow stays at `.github/workflows/demo-token-scope.yaml`. GitHub runs workflows only from that folder.

1. Open a pull request that changes the file, or run `demo-token-scope` from the Actions tab.
2. Open the run. Compare the log of the job `with-env` with the log of the job `with-output`.

The expected log lines are in [the demo section](docs/token-scope.md#the-demo).

## Docs

- [Tokens in GitHub Actions](docs/token-scope.md): the idea, the picture, the flow, the demo and the limits.
- [Diagrams](docs/diagrams/README.md): the draw.io source of the picture.
- [LinkedIn post](docs/linkedin-post.md): the draft.
