-- Step 5.5: mini.nvim goodies. The standalone repos are added to vim.pack in
-- init.lua; mini.icons (spec 2.2) lives in its own plugins/icons.lua.

-- Automatic pair insert/close with defaults, plus command mode:
-- mini.pairs enables insert mode by default only (terminal too, but the
-- spec doesn't ask for it); command mode gets the same pair handling on
-- the command line.
require("mini.pairs").setup({
	modes = { insert = true, command = true },
})

-- Better around/inside textobjects. n_lines = 500 (default: 50) widens
-- the neighborhood mini.ai searches within for a textobject.
require("mini.ai").setup({
	n_lines = 500,
})

-- Surroundings: add (sa), delete (sD), replace (sr). Keep the existing sd/sf
-- split mappings; mini.surround's find mappings are disabled because spec 5.5
-- only requires add/delete/replace.
require("mini.surround").setup({
	mappings = {
		delete = "sD",
		find = "",
		find_left = "",
	},
})

-- Git signs come from mini.diff, not gitsigns.nvim. Snacks' statuscolumn
-- includes MiniDiffSign in its default Git sign patterns.
local diff = require("mini.diff")
diff.setup({
	source = diff.gen_source.git(),
})
