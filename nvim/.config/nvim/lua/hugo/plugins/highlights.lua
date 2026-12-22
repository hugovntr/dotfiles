-- Small highlights (spec 4.2): todo keyword highlighting and color swatches.

-- todo-comments highlights TODO / FIX / WARN / ... in comments. The spec
-- wants default settings, and a bare setup() is exactly that: no options
-- are passed and the plugin merges its own defaults. setup() is also what
-- registers the highlight autocmds -- plugin/todo.vim only defines the
-- :Todo* search commands.
require("todo-comments").setup()

-- Upstream gap (todo-comments 1.5.0, perf commit 3434264): the highlighter
-- only re-arms its one-shot 200 ms update timer the first time it sees a
-- window, so :e-ing a new file into an already-seen window leaves TODOs
-- unhighlighted until the first edit or scroll. Re-arm the plugin's own
-- throttled update on every buffer display -- the same call its WinScrolled
-- hook makes. Drop this if upstream ever fixes the tracking.
vim.api.nvim_create_autocmd("BufWinEnter", {
	callback = function()
		-- setup() is deferred to the first event-loop tick, and the very
		-- first BufWinEnter can beat it: Config.options.highlight only
		-- exists once the deferred setup has run.
		if require("todo-comments.config").options.highlight then
			require("todo-comments.highlight").update()
		end
	end,
})

-- nvim-highlight-colors paints color literals as backgrounds. hex, rgb,
-- hsl and CSS variables (var usage) are already on by default; ANSI is
-- not, so it is enabled here. Tailwind stays off -- also a plugin default,
-- but spelled out because the spec calls it out. setup() is what activates
-- the plugin's autocmds (they are gated on an internal loaded flag).
require("nvim-highlight-colors").setup({
	render = "background",
	enable_ansi = true,
	enable_tailwind = false,
})

-- Neovim paints LSP document colors by default, which would double-paint
-- the swatches above once a server answers textDocument/documentColor.
-- The global opt-out marker persists for clients that attach later (the
-- first LSP servers arrive in step 5.1).
vim.lsp.document_color.enable(false)
