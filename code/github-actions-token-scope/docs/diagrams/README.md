# Diagrams

| File | Use |
|---|---|
| `token-scope.drawio` | Source of the diagram. Two lanes, one for each job of `demo-token-scope.yaml`. Each lane has the fetch step, the place that holds the token, the later steps and the log line of each. In the lane `with-env` the token is in the job env, and a later step prints its base64 value. The red box is that log line. In the lane `with-output` the token is in a step output, and only the named step has it. Orange arrows mark the token path. |
| `token-scope.svg` | The diagram as a plain SVG, drawn at the same coordinates. |
| `token-scope.png` | The PNG of the SVG, 2x with a white background. Upload it with the LinkedIn post. |

After you edit the `.drawio` file:

1. Change the SVG at the same coordinates.
2. Make the PNG, from the repo root: `just diagram-png code/github-actions-token-scope/docs/diagrams/token-scope.svg`.
3. Read every label in the PNG, as `docs/agents/diagrams.md` requires.
