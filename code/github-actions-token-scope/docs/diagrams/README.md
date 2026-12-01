# Diagrams

| File | Use |
|---|---|
| `token-scope.drawio` | Source of the diagram. Two lanes: the token in the job env, and the token in a step output. Each lane has three boxes: the fetch step, the place that holds the token, and the steps that have it. The red box marks the risk: a base64 print passes the mask. Orange arrows mark the token path. |
| `token-scope.svg` | The diagram as a plain SVG, drawn at the same coordinates. |
| `token-scope.png` | The PNG of the SVG, 2x with a white background. Upload it with the LinkedIn post. |

After you edit the `.drawio` file:

1. Change the SVG at the same coordinates.
2. Make the PNG, from the repo root: `just diagram-png code/github-actions-token-scope/docs/diagrams/token-scope.svg`.
3. Read every label in the PNG, as `docs/agents/diagrams.md` requires.
