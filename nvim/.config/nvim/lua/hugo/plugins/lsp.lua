-- Step 5.1: language servers.
-- mason installs the binaries (its bin dir goes onto PATH via setup()),
-- mason-tool-installer drives that on start -- its plugin/ script fires
-- run_on_start on VimEnter, so setup() only has to carry the tool list.
-- nvim-lspconfig supplies per-server defaults, resolved from lsp/*.lua on
-- the runtimepath; the customizations in after/lsp/ extend or override
-- those (Neovim's lsp machinery autoloads them, nothing to require here).

require("mason").setup({
	registries = {
		"github:mason-org/mason-registry",
		-- roslyn lives here, not in the upstream registry
		"github:Crashdummyy/mason-registry",
	},
})

-- Mason package names (not lspconfig server names). run_on_start = true
-- and auto_update = false are mti defaults, spelled out because the spec
-- pins "install on start, never auto-update".
require("mason-tool-installer").setup({
	ensure_installed = {
		"astro-language-server",
		"biome",
		"clangd",
		"css-lsp",
		"emmet-language-server",
		"eslint-lsp",
		"gopls",
		"html-lsp",
		"json-lsp",
		"ltex-ls-plus",
		"lua-language-server",
		"marksman",
		"pyright",
		"roslyn",
		"ruff",
		"rust-analyzer",
		"shfmt",
		"stylua",
		"tailwindcss-language-server",
		"tree-sitter-cli",
		"vtsls",
		"yaml-language-server",
	},
	auto_update = false,
})

-- Every server gets file-rename support: advertise the workspace
-- fileOperations capabilities so oil's rename flow (lsp_file_methods in
-- oil.lua) can ask servers to update imports. The wildcard config is the
-- merge base for every resolved server config, including roslyn.nvim's
-- server config.
vim.lsp.config("*", {
	capabilities = {
		workspace = {
			fileOperations = {
				didRename = true,
				willRename = true,
			},
		},
	},
})

-- lspconfig server names for the mason packages above. roslyn.nvim supplies
-- the `roslyn` config (including its Razor integration). stylua maps to an
-- LSP mode (stylua --lsp) per the registry metadata and lspconfig. shfmt and
-- tree-sitter-cli are plain tools: installed, never enabled as servers.
-- Use the maintained Roslyn integration with the existing Mason package and
-- let Roslyn own project file watching, as in the previous configuration.
require("roslyn").setup({ filewatching = "roslyn" })

vim.lsp.enable({
	"astro",
	"biome",
	"clangd",
	"cssls",
	"emmet_language_server",
	"eslint",
	"gopls",
	"html",
	"jsonls",
	"ltex_plus",
	"lua_ls",
	"marksman",
	"pyright",
	"roslyn",
	"ruff",
	"rust_analyzer",
	"stylua",
	"tailwindcss",
	"vtsls",
	"yamlls",
})

-- Step 5.2: LSP keymaps. The action keys are buffer-local on LspAttach, so
-- they only exist where a server is attached. Navigation-style actions use
-- the snacks picker where possible; the rest are core vim.lsp.buf calls.
local function go_to_source_definition()
	vim.lsp.buf.definition({
		on_list = function(what)
			-- TypeScript definitions often point at declaration files. Keep
			-- looking for the actual source instead of landing in node_modules.
			what.items = vim.tbl_filter(function(item)
				local filename = (item.filename or ""):lower()
				return not filename:match("%.d%.tsx?$")
			end, what.items)
			if #what.items == 0 then
				vim.notify("No source definition found (declaration files excluded)", vim.log.levels.INFO)
				return
			end
			vim.fn.setqflist({}, " ", what)
			if #what.items == 1 then
				vim.cmd("cfirst")
			else
				vim.cmd("botright copen")
			end
		end,
	})
end

local function go_to_implementation_or_source()
	local filetype = vim.bo.filetype
	if filetype == "typescript" or filetype == "typescriptreact" then
		go_to_source_definition()
	else
		Snacks.picker.lsp_implementations()
	end
end

vim.api.nvim_create_autocmd("LspAttach", {
	callback = function(ev)
		local map = function(modes, keys, fn, desc)
			vim.keymap.set(modes, keys, fn, { buffer = ev.buf, desc = desc })
		end
		map("n", "gd", Snacks.picker.lsp_definitions, "Go to definition")
		map("n", "gD", vim.lsp.buf.declaration, "Go to declaration")
		map("n", "gy", Snacks.picker.lsp_type_definitions, "Go to type definition")
		map("n", "gr", Snacks.picker.lsp_references, "List references")
		-- gi replaces the native "go to last insert" in LSP buffers; TypeScript
		-- uses source definitions (excluding .d.ts), other languages implementations.
		map("n", "gi", go_to_implementation_or_source, "Go to implementation / source definition")
		map("n", "K", vim.lsp.buf.hover, "Show hover docs")
		map("n", "gK", vim.lsp.buf.signature_help, "Show signature help")
		-- insert-mode <C-k> shadows the digraph prefix; the spec chose it
		map("i", "<C-k>", vim.lsp.buf.signature_help, "Show signature help")
		map("n", "<leader>ca", vim.lsp.buf.code_action, "Show code actions")
		map("n", "ss", vim.lsp.buf.code_action, "Show code actions")
		map("n", "<leader>rn", vim.lsp.buf.rename, "Rename symbol")
		map("n", "<leader>fm", function()
			vim.lsp.buf.format({ async = true })
		end, "Format now")
	end,
})

-- Global on purpose: LSP info matters most where no server attached at
-- all. :checkhealth vim.lsp is the info page -- lspconfig's :LspInfo
-- alias is NOT registered on 0.13, its plugin script early-returns
-- because the builtin :lsp subcommands (enable/disable/restart/stop)
-- exist.
vim.keymap.set("n", "<leader>cl", "<Cmd>checkhealth vim.lsp<CR>", { desc = "Show LSP info" })

-- Step 5.3: diagnostics display. "Underlined" is the DiagnosticUnderline*
-- handler (on by default; the docs call the option a misnomer -- it also
-- drives the DiagnosticUnnecessary/Deprecated attention highlights).
-- update_in_insert = false keeps the display from churning while typing:
-- diagnostics refresh on InsertLeave instead. severity_sort lets the
-- highest severity win on a line -- signs, virtual text order and
-- highlights -- which is the spec's error-beats-hint gutter example.
vim.diagnostic.config({
	underline = true,
	update_in_insert = false,
	severity_sort = true,

	-- Inline "● message" with the prefix in the severity's colour (the
	-- default prefix is a square). 'if_many' appends the source only when
	-- the buffer holds diagnostics from more than one source.
	virtual_text = {
		prefix = "●",
		source = "if_many",
	},

	-- Gutter icons: mini.icons has no diagnostic category -- it explicitly
	-- is not meant to cover every use case -- so these are the same four
	-- glyphs the statusline's diagnostics segment carries (spec 2.5, from
	-- the previous config). Gutter and statusline share one icon set; if
	-- that set ever changes, it changes here too.
	signs = {
		text = {
			[vim.diagnostic.severity.ERROR] = vim.fn.nr2char(0xF057) .. " ",
			[vim.diagnostic.severity.WARN] = vim.fn.nr2char(0xF071) .. " ",
			[vim.diagnostic.severity.INFO] = vim.fn.nr2char(0xF05A) .. " ",
			[vim.diagnostic.severity.HINT] = vim.fn.nr2char(0xF0EB) .. " ",
		},
	},
})
