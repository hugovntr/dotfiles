-- Step 5.6: Formatting -- conform.nvim formats on save with a 1s timeout,
-- falling back to LSP formatting when no conform formatter applies.
--
-- Command resolution: nvim inherits the launching shell's PATH, and this
-- machine's two shells differ. zsh (the login shell) lacks /opt/homebrew/bin
-- and ~/.local/bin (brew's shellenv is commented out in .zprofile; uv's PATH
-- script is never sourced) and has no node at all. The dotfiles-managed fish
-- config adds homebrew, ~/.local/bin and fnm's node. So bare-name resolution
-- depends on which shell launches nvim; each override below prefers a known
-- absolute location and falls back to the bare name
-- (conform.util.find_executable), making formatting shell-agnostic:
--
--   biome        mason's `biome` bin is a node shim (#!/usr/bin/env node) and
--                zsh has no node; use the platform-native CLI that ships
--                inside mason's package instead (the optional @biomejs/cli-*
--                dependency was missing from its node_modules -- an npm
--                optional-deps quirk -- and has been re-installed there).
--                Spec 5.1 says mason never auto-updates, so this stays put.
--   mdformat     the user's uv tool at ~/.local/bin/mdformat (gfm, footnote,
--                wikilink, alerts, frontmatter plugins included). Mason also
--                offers mdformat (pypi) but its installer drives the system
--                python3 (3.9 under zsh; mdformat needs >=3.10) and the
--                install never completes -- deliberately NOT added to
--                mason-tool-installer; the uv tool is the better binary.
--   fish_indent  not in mason-registry; brew's fish is installed, so point
--                at /opt/homebrew/bin/fish_indent (zsh can't see that dir).

local util = require("conform.util")

local biome_os = ({ OSX = "darwin", Linux = "linux", Windows = "win32" })[jit.os] or jit.os:lower()
local biome_arch = vim.uv.os_uname().machine == "x86_64" and "x64" or vim.uv.os_uname().machine
local biome_native = vim.fn.stdpath("data")
	.. ("/mason/packages/biome/node_modules/@biomejs/cli-%s-%s/biome"):format(biome_os, biome_arch)

require("conform").setup({
	-- Spec table. ts/tsx/js/jsx are the vim filetypes typescript,
	-- typescriptreact, javascript, javascriptreact; nvim detects .bash files
	-- as filetype `sh`, so the sh entry covers them (the bash key is kept
	-- for spec fidelity and in case detection ever changes).
	formatters_by_ft = {
		astro = { "biome" },
		typescript = { "biome" },
		typescriptreact = { "biome" },
		javascript = { "biome" },
		javascriptreact = { "biome" },
		json = { "biome" },
		markdown = { "mdformat" },
		lua = { "stylua" },
		sh = { "shfmt" },
		bash = { "shfmt" },
		zsh = { "shfmt" },
		fish = { "fish_indent" },
	},

	-- Function form: conform passes the bufnr, and returning nil skips
	-- formatting for that buffer -- :ToggleFormat (config/commands.lua)
	-- flips the flag. Spec: 1s timeout, LSP fallback.
	format_on_save = function(bufnr)
		if vim.b[bufnr].disable_format_on_save then
			return nil
		end
		return {
			timeout_ms = 1000,
			lsp_fallback = true,
		}
	end,

	formatters = {
		biome = { command = util.find_executable({ biome_native }, "biome") },
		mdformat = { command = util.find_executable({ vim.fn.expand("~/.local/bin/mdformat") }, "mdformat") },
		fish_indent = { command = util.find_executable({ "/opt/homebrew/bin/fish_indent" }, "fish_indent") },
	},
})
