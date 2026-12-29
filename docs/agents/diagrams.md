# Diagrams

Draw a flow or a system as a diagram, and keep the text short. Use a Mermaid `sequenceDiagram` for a flow over time. Draw all other diagrams with the draw.io MCP tool `mcp__drawio__create_diagram` and its `xml` input. Do this also when the diagram is only for the chat.

- Give the user the edit link that the tool returns. The user does the review at that link. For each change, call the tool again and give the new link. Continue until the user approves the diagram.
- If the diagram goes in the repo, save it after the user approves it. Save the approved XML as `<name>.drawio`, and save the `.svg` in `docs/diagrams/`. Add each file to its README table.
- Make the `.png` from the SVG: `just diagram-png docs/diagrams/<name>.svg`. The recipe writes the PNG next to the SVG, 2x on white. `resvg` comes from `mise.toml`, and the font from the host. If `just` or `resvg` is missing, ask the user to run the command on the host.
- For a `.drawio` with HTML labels or AWS shapes (`mxgraph.aws4`), use `just diagram-export <file>`. `resvg` does not draw these labels. The recipe calls the draw.io CLI and writes `<page name>.svg` and `.png` for each page. The sandbox has no draw.io, so push the `.drawio` to a feature branch. The workflow `drawio-export` runs the recipe and commits the images to the branch. Pull the branch, then read the PNG.
- Show only what the user named. Add no legend, caption or before-and-after pair unless asked.
- Match the style of the newest `.drawio`. Make boxes `rounded=1` and arrows `curved=1`.
- Start each arrow of a fan at a different point on its source box. Leave 80 px between joined rows.
- Take every fact from a repo file. Before you report, check that the XML parses and read every label in the PNG.
- A PR body shows only an SVG. Push it first, then link it as `https://github.com/raghav19/engineersdaybook/blob/<sha>/<path>.svg?raw=true`.
