-- stevearc/oil.nvim: file explorer (spec 3.2). Takes over directory buffers
-- and disables netrw. The icon column picks up MiniIcons automatically (it
-- prefers _G.MiniIcons, and icons.lua is required before this file).
--
-- Inside oil, "-" (parent dir) and the rest of the explorer keys come from
-- oil's default keymaps; "q" is added below because oil does not map it by
-- default. The <C-e> float toggle lives in keymaps.lua.
require("oil").setup({
	default_file_explorer = true,
	-- size and mtime carry the OilDim group (defined at the bottom of this
	-- file); oil applies a column's `highlight` conf to its rendered text.
	-- The "-" placeholder for directories needs nothing: oil's OilEmpty is
	-- linked to Comment, which is the same grey.
	columns = {
		"icon",
		{ "size", highlight = "OilDim" },
		{ "mtime", highlight = "OilDim" },
	},
	view_options = {
		show_hidden = true,
		-- the synthetic "../" entry is never shown (spec 3.2). The "-" keymap
		-- still goes to the parent: it is buffer-local (so it wins over the
		-- global decrement map) and navigates via the buffer URL, not through
		-- this entry.
		is_always_hidden = function(name, bufnr)
			return name == ".."
		end,
	},
	-- at most 180 columns wide and 24 high with rounded corners; oil centers
	-- whatever size results (row/col are computed from the final dimensions).
	-- No line numbers: the float inherits number/relativenumber otherwise,
	-- and snacks' statuscolumn renders them from those options.
	float = {
		max_width = 180,
		max_height = 24,
		border = "rounded",
		win_options = {
			number = false,
			relativenumber = false,
			-- hide the end-of-buffer "~" markers: an empty fillchars value
			-- is rejected (E1511), so eob gets a single space. Entries
			-- omitted here fall back to their defaults, so nothing else
			-- changes in oil windows
			fillchars = "eob: ",
		},
	},
	-- the same for oil buffers shown in ordinary windows
	win_options = {
		number = false,
		relativenumber = false,
		fillchars = "eob: ",
	},

	preview_win = {
		disable_preview = function(filename)
			return vim.fn.getfsize(filename) > 1024 * 1024 -- over 1 MiB
		end,
	},
	-- renaming/moving files asks the LSP to update imports
	-- (willRenameFiles), and the edits it produces are saved automatically
	lsp_file_methods = {
		enabled = true,
		autosave_changes = true,
	},
	keymaps = {
		["q"] = { "actions.close", mode = "n" },
	},
})

-- Left edge padding (spec 3.2): 2 spaces between the border and the entries.
-- oil has no content-padding option -- a whitespace-only column renders as
-- the "-" placeholder -- so this wraps the icon column, the first visible one
-- after the concealed id. Parsing stays intact: oil's parse_col strips
-- leading whitespace before calling a column's parse function.
local columns = require("oil.columns")
-- get_column(nil, ...) reads the global registry, where the icon column lives
-- whenever an icon provider exists (mini.icons, set up before this file)
local icon = columns.get_column(nil, "icon")
if icon then
	columns.register("icon", {
		render = function(entry, conf, bufnr)
			-- the column returns { text, highlight }; keep both
			local chunk = icon.render(entry, conf, bufnr)
			if type(chunk) == "table" then
				return { "  " .. chunk[1], chunk[2] }
			end
			return "  " .. chunk
		end,
		parse = icon.parse,
	})
end

-- Dimmed grey for the size/mtime columns: the theme's bright_black, the
-- same grey Comment (and therefore OilEmpty) already use. Oil defines its
-- own groups with default=true, so a plain set_hl wins; re-applied on
-- ColorScheme like the tabline and statusline do.
local function apply_highlights()
	local generated = require("hugo.custom.unified.generated")
	local palette = generated[vim.o.background] or generated[generated.mode]
	vim.api.nvim_set_hl(0, "OilDim", { fg = palette.colors.bright_black })
end

apply_highlights()

vim.api.nvim_create_autocmd("ColorScheme", {
	callback = apply_highlights,
})
