# Diagrams

Draw a flow or a system as a diagram, and keep the text short. Use a Mermaid `sequenceDiagram` for a flow over time. Use draw.io for the picture of a system.

- Save `<name>.drawio` and `.svg` in `docs/diagrams/`. Add each file to its README table.
- Make the `.png` from the SVG: `just diagram-png docs/diagrams/<name>.svg`. The recipe writes the PNG next to the SVG, 2x on white. The sandbox image has `resvg` and the font. If `just` or `resvg` is missing, ask the user to run the command on the host.
- For a `.drawio` with HTML labels or AWS shapes (`mxgraph.aws4`), push it to a feature branch. `resvg` does not draw these labels. The workflow `drawio-export` exports each page of each changed `.drawio` to `<page name>.svg` and `.png`, and commits them to the branch. Pull the branch, then read the PNG.
- Show only what the user named. Add no legend, caption or before-and-after pair unless asked.
- Match the style of the newest `.drawio`. Make boxes `rounded=1` and arrows `curved=1`.
- Start each arrow of a fan at a different point on its source box. Leave 80 px between joined rows.
- Take every fact from a repo file. Before you report, check that the XML parses and read every label in the PNG.
