-- nvim-treesitter (main branch, the rewrite): parser management, plus a
-- FileType autocmd that starts highlighting and Treesitter indent when a
-- parser exists (spec 4.1). No setup() call: the README states defaults
-- suffice, and the only setup option (install_dir, default
-- stdpath("data")/site) is already on the runtime path.

-- Building parsers shells out to the bare `tree-sitter` CLI. Mason owns
-- tree-sitter-cli and puts its bin directory on PATH; mason-tool-installer
-- may still be installing that CLI when this file is loaded.
local parsers = {
	"bash",
	"c",
	"html",
	"htmldjango",
	"lua",
	"luadoc",
	"go",
	"markdown",
	"markdown_inline",
	"vim",
	"vimdoc",
	"python",
	"javascript",
	"typescript",
	"tsx",
	"json",
	"dockerfile",
	"yaml",
	"toml",
}

local install_started = false
local function mason_tree_sitter()
	local root = vim.env.MASON or vim.fs.joinpath(vim.fn.stdpath("data"), "mason")
	return vim.fs.joinpath(root, "bin", "tree-sitter")
end

local function install_parsers()
	if install_started or vim.fn.executable(mason_tree_sitter()) ~= 1 then
		return
	end
	install_started = true
	-- install() is asynchronous and a no-op for parsers already present.
	require("nvim-treesitter").install(parsers)
end

-- Use an already-ready CLI immediately, and retry after Mason's startup
-- tool check in case it had to install tree-sitter-cli first.
vim.api.nvim_create_autocmd("VimEnter", {
	callback = function()
		vim.schedule(install_parsers)
	end,
})
vim.api.nvim_create_autocmd("User", {
	pattern = "MasonToolsUpdateCompleted",
	callback = install_parsers,
})

-- The main branch defines mappings explicitly rather than accepting the
-- old textobjects.keymaps table. Mapping setup lives in plugins/keymaps.lua.
require("nvim-treesitter-textobjects").setup({
	select = { lookahead = true },
})

-- nvim-treesitter (main) keeps its queries under runtime/queries/, but vim.pack
-- puts the plugin root on the runtimepath while Neovim resolves queries at
-- <runtimepath>/queries/. Without runtime/ on the path the indent queries are
-- never found: get_indent() returns 0 and treesitter indentation silently does
-- nothing. The indentexpr set below overrides smartindent, so there is no
-- fallback. Add the runtime dir, guarded against a changed layout.
for _, dir in ipairs(vim.split(vim.o.runtimepath, ",")) do
	if vim.fs.basename(dir) == "nvim-treesitter" then
		local runtime = vim.fs.joinpath(dir, "runtime")
		if vim.fn.isdirectory(runtime) == 1 and not vim.o.runtimepath:find(runtime, 1, true) then
			vim.opt.runtimepath:append(runtime)
		end
		break
	end
end

-- get_lang() maps filetype -> language name (aliases included);
-- language.add() returns true only when the parser loads, so filetypes
-- without one (oil, netrw, ...) are skipped silently. The indentexpr
-- string is spelled exactly as the plugin's README requires.
vim.api.nvim_create_autocmd("FileType", {
	callback = function(args)
		local lang = vim.treesitter.language.get_lang(args.match)
		if lang and vim.treesitter.language.add(lang) then
			vim.treesitter.start()
			vim.bo.indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
		end
	end,
})

-- Keep parsers in sync with the plugin version (spec 4.1): :TSUpdate --
-- the main branch's command -- updates parsers to the revisions pinned in
-- the plugin's manifest. Follows the vim.pack PackChanged hook example:
-- command-based hooks load the plugin first. Only kind "update" acts: a
-- fresh install has no parsers yet (install() above covers those) and a
-- delete leaves nothing to update.
vim.api.nvim_create_autocmd("PackChanged", {
	callback = function(ev)
		if ev.data.spec.name == "nvim-treesitter" and ev.data.kind == "update" then
			if not ev.data.active then
				vim.cmd.packadd("nvim-treesitter")
			end
			vim.cmd("TSUpdate")
		end
	end,
})
