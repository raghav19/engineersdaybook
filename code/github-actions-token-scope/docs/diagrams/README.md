# Diagrams

| File | Use |
|---|---|
| `token-scope.drawio` | Source of the diagram. Two lanes show the same row of steps: the fetch step and three later steps. In the first lane the token is in the job env. Each later step is red and has a `TOKEN` tag. In the second lane the token is in a step output. Only the named step has a `TOKEN` tag. The other steps are grey and have a `no TOKEN` tag. A note at the end of each lane gives the result. Grey arrows show the order of the steps. |
| `token-scope.svg` | The diagram as a plain SVG, drawn at the same coordinates. |
| `token-scope.png` | The PNG of the SVG, 2x with a white background. Upload it with the LinkedIn post. |

After you edit the `.drawio` file:

1. Change the SVG at the same coordinates.
2. Make the PNG, from the repo root: `just diagram-png code/github-actions-token-scope/docs/diagrams/token-scope.svg`.
3. Read every label in the PNG, as `docs/agents/diagrams.md` requires.
