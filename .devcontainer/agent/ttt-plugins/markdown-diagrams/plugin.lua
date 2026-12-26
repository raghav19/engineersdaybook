-- Shows the Markdown preview of TTT with the Mermaid diagrams drawn as text.
-- Docs: https://github.com/eugenioenko/ttt/blob/v2.0.0/docs-web/src/content/docs/guides/plugin-authoring.md
local ttt, editor = require("ttt"), require("ttt.editor")
local fs, sys = require("ttt.fs"), require("ttt.system")

local function preview()
	local page = sys.exec("md-diagrams", {}, { stdin = editor.buffer_text() }).stdout
	local title = "Preview: " .. editor.file_name()
	ttt.open_tab({
		title = title,
		render = function(panel) panel:markdown({ text = page, padding_left = 2, padding_top = 1 }) end,
		on_event = function(ev) if ev.key == "q" then ttt.close_tab(title) end end,
	})
end

-- The preview button of TTT sends no event. TTT writes its state to state.json.
-- The pattern finds the "show source" icon: "#", or U+F121 with a Nerd Font.
ttt.set_interval(200, function()
	local state = editor.language() == "Markdown" and fs.read("{config}/state.json")
	if state and state:find('"markdownPreview": true', 1, true) and ttt.screenshot():find("[#\161]%s+⋮") then
		ttt.exec_command("editor.toggleMarkdownPreview")
		preview()
	end
end)

ttt.register({
	commands = { { id = "markdownDiagrams.open", title = "Preview with Diagrams", handler = preview } },
	keybindings = { { key = "ctrl+k v", command = "markdownDiagrams.open" } },
})
