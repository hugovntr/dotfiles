vim.pack.add({
	"https://github.com/echasnovski/mini.icons",
	"https://github.com/rachartier/tiny-cmdline.nvim",
	"https://github.com/mrjones2014/smart-splits.nvim",
	"https://github.com/sunaku/tmux-navigate",
	"https://github.com/folke/snacks.nvim",
	"https://github.com/folke/persistence.nvim",
	"https://github.com/stevearc/oil.nvim",
	-- the spec pins the rewrite on the "main" branch (version = git branch)
	{
		src = "https://github.com/nvim-treesitter/nvim-treesitter",
		version = "main",
	},
	-- textobjects must use main too: master is frozen and uses the old API.
	{
		src = "https://github.com/nvim-treesitter/nvim-treesitter-textobjects",
		version = "main",
	},
	"https://github.com/folke/todo-comments.nvim",
	-- todo-comments' search features require plenary (vim.pack has no
	-- dependency resolution)
	"https://github.com/nvim-lua/plenary.nvim",
	"https://github.com/brenoprata10/nvim-highlight-colors",
	-- step 5.1: mason installs the LSP servers/tools, mason-tool-installer
	-- drives it on start; lspconfig supplies the server defaults;
	-- schemastore feeds JSON/YAML schema catalogs to jsonls/yamlls
	"https://github.com/mason-org/mason.nvim",
	"https://github.com/WhoIsSethDaniel/mason-tool-installer.nvim",
	"https://github.com/neovim/nvim-lspconfig",
	"https://github.com/seblyng/roslyn.nvim",
	"https://github.com/b0o/schemastore.nvim",
	-- step 5.4: completion, pinned to the stable "v1" branch. Default
	-- branch (main) is v2: author-flagged "under active development with
	-- many breaking changes", and it needs a second native plugin
	-- (saghen/blink.lib) plus release-asset downloads. The spec's fuzzy /
	-- sort / cmdline details map 1:1 onto v1's schema, and v1 auto-wires
	-- LSP capabilities into vim.lsp.config('*') at startup.
	{
		src = "https://github.com/saghen/blink.cmp",
		version = "v1",
	},
	-- step 5.5: mini.nvim goodies -- pairs (insert + command mode),
	-- ai (textobjects, n_lines 500), surround (add/delete/replace)
	"https://github.com/echasnovski/mini.pairs",
	"https://github.com/echasnovski/mini.ai",
	"https://github.com/echasnovski/mini.surround",
	-- Git diff signs; Snacks' statuscolumn already recognizes MiniDiffSign.
	"https://github.com/echasnovski/mini.diff",
	-- step 5.6: formatting -- conform drives the mason-installed
	-- formatter binaries (biome, mdformat, stylua, shfmt, fish_indent)
	"https://github.com/stevearc/conform.nvim",
})

require("hugo.plugins.colors")
require("hugo.plugins.icons")
require("hugo.plugins.tabline")
require("hugo.plugins.ui")
require("hugo.plugins.navigation")
require("hugo.plugins.persistence")
require("hugo.plugins.snacks")
require("hugo.plugins.oil")
require("hugo.plugins.statusline")
-- Mason sets up its bin directory before Treesitter schedules parser installs.
require("hugo.plugins.lsp")
require("hugo.plugins.treesitter")
require("hugo.plugins.highlights")
require("hugo.plugins.format")
require("hugo.plugins.blink")
require("hugo.plugins.mini")
require("hugo.plugins.keymaps")
