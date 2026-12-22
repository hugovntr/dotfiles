-- Fully custom statusline (spec 2.5). 'statusline' takes no Lua function in
-- this Neovim build, so each window's string is rebuilt by the autocmds at
-- the bottom of this file. laststatus=3 shows one status line at the bottom
-- of the screen; building per window keeps the file and path tied to the
-- buffer displayed by that window, including during window switches.
--
--   left:   mode  filename+unsaved-dot  folder dir  diagnostics  branch
--   right:  macro-recording  lsp,list  icon filetype
--
-- The spec's example uses one space at the edges and two spaces between
-- segments; the unsaved dot stays on the filename segment.

-- Items are separated by 2 empty spaces
local SEP = "  "

-- 1-space x-padding around the bar itself, matching the spec's example
local PAD = " "

-- Glyphs embedded in the spec (folder, macro record) and the diagnostic icons
-- carried over from the previous config's statusline
local FOLDER = vim.fn.nr2char(0xEAF7)
local RECORD = vim.fn.nr2char(0xEBA7)

local DIAG = {
	[vim.diagnostic.severity.ERROR] = { glyph = vim.fn.nr2char(0xF057), hl = "DiagnosticError" },
	[vim.diagnostic.severity.WARN] = { glyph = vim.fn.nr2char(0xF071), hl = "DiagnosticWarn" },
	[vim.diagnostic.severity.INFO] = { glyph = vim.fn.nr2char(0xF05A), hl = "DiagnosticInfo" },
	[vim.diagnostic.severity.HINT] = { glyph = vim.fn.nr2char(0xF0EB), hl = "DiagnosticHint" },
}

-- Escape % so names survive statusline parsing (a bare % starts an item code)
local function esc(s)
	return (s:gsub("%%", "%%%%"))
end

-- The spec defines three indicators (I/N/V); every other mode falls into the
-- closest family: replace behaves like insert, select like visual, and
-- cmdline/terminal/hit-enter modes fall back to normal
local MODES = {
	i = { "I", "StatusLineInsert" },
	R = { "I", "StatusLineInsert" },
	v = { "V", "StatusLineVisual" },
	V = { "V", "StatusLineVisual" },
	["\22"] = { "V", "StatusLineVisual" }, -- Ctrl-V visual block
	s = { "V", "StatusLineVisual" },
	S = { "V", "StatusLineVisual" },
}

local function mode_segment()
	local m = MODES[vim.fn.mode():sub(1, 1)] or { "N", "StatusLineNormal" }
	return "%#" .. m[2] .. "#" .. m[1]
end

-- Branch of the repository the buffer belongs to, or "" when there is none.
-- Walks up from the file's directory looking for .git (a directory, or a
-- "gitdir:" pointer file for worktrees/submodules), then reads HEAD.
local function git_branch(bufname)
	if bufname == "" then
		return ""
	end
	local dir = vim.fn.fnamemodify(bufname, ":h")
	while dir ~= "" and dir ~= "." do
		local git = dir .. "/.git"
		local head
		if vim.fn.isdirectory(git) == 1 then
			head = git .. "/HEAD"
		elseif vim.fn.filereadable(git) == 1 then
			local target = (vim.fn.readfile(git)[1] or ""):match("^gitdir:%s*(.+)$")
			if target then
				if target:sub(1, 1) ~= "/" then
					target = dir .. "/" .. target
				end
				head = target .. "/HEAD"
			end
		end
		if head and vim.fn.filereadable(head) == 1 then
			-- A detached HEAD holds a bare sha; only "ref:" lines name a branch
			local ref = vim.fn.readfile(head)[1] or ""
			return ref:match("^ref: refs/heads/(.+)$") or ""
		end
		local parent = vim.fn.fnamemodify(dir, ":h")
		if parent == dir then
			break
		end
		dir = parent
	end
	return ""
end

-- Directory of the buffer relative to the cwd, or "" when the file sits in
-- the cwd itself (or has no directory)
local function rel_dir(bufname)
	local dir = vim.fn.fnamemodify(bufname, ":h")
	if dir == "" or dir == "." then
		return ""
	end
	local cwd = vim.fn.getcwd()
	if dir == cwd then
		return ""
	end
	local prefix = cwd .. "/"
	if dir:sub(1, #prefix) == prefix then
		return dir:sub(#prefix + 1)
	end
	return dir -- outside the cwd: keep the absolute form
end

local function build(buf)
	local name = vim.api.nvim_buf_get_name(buf)

	local left = { mode_segment() }

	-- Active file name and unsaved dot form one segment: bold white name,
	-- followed by the tabline-style green dot when modified
	local file = {}
	if name ~= "" then
		file[#file + 1] = "%#StatusLineFile#" .. esc(vim.fn.fnamemodify(name, ":t"))
	end
	if vim.bo[buf].modified then
		file[#file + 1] = "%#StatusLineModified#●"
	end
	if #file > 0 then
		left[#left + 1] = table.concat(file, " ")
	end

	-- Directory of the file relative to the cwd, prefixed with the folder
	-- icon; the whole segment is dimmed gray
	local dir = rel_dir(name)
	if dir ~= "" then
		left[#left + 1] = "%#StatusLineDim#" .. FOLDER .. " " .. esc(dir)
	end

	-- Diagnostics of the current buffer, only the severities present
	local counts = vim.diagnostic.count(buf)
	local diags = {}
	for _, sev in ipairs({ 1, 2, 3, 4 }) do
		if (counts[sev] or 0) > 0 then
			diags[#diags + 1] = "%#" .. DIAG[sev].hl .. "#" .. DIAG[sev].glyph .. " " .. counts[sev]
		end
	end
	if #diags > 0 then
		left[#left + 1] = table.concat(diags, " ")
	end

	-- Git branch, when the buffer lives in a repository
	local branch = git_branch(name)
	if branch ~= "" then
		left[#left + 1] = "%#StatusLineNormal#" .. esc(branch)
	end

	local right = {}

	-- Macro recording: record icon plus the register, in ErrorMsg
	local reg = vim.fn.reg_recording()
	if reg ~= "" then
		right[#right + 1] = "%#ErrorMsg#" .. RECORD .. " " .. reg
	end

	-- Attached LSPs, comma separated with spaces, dimmed gray
	local clients = vim.lsp.get_clients({ bufnr = buf })
	if #clients > 0 then
		local names = {}
		for _, client in ipairs(clients) do
			names[#names + 1] = client.name
		end
		right[#right + 1] = "%#StatusLineDim#" .. table.concat(names, ", ")
	end

	-- File type with its prefix icon, in the normal-mode highlight group
	local ft = vim.bo[buf].filetype
	if ft ~= "" then
		right[#right + 1] = "%#StatusLineNormal#" .. MiniIcons.get("filetype", ft) .. " " .. ft
	end

	return PAD .. table.concat(left, SEP) .. "%=" .. table.concat(right, SEP) .. PAD
end

local function rebuild()
	-- Early startup has no window yet; the first BufWinEnter/WinEnter renders.
	-- 'statusline' is window-local: build from each window's buffer rather
	-- than pushing the current buffer's string to every window. Floats are
	-- skipped (same guard as the tabline: tiny-cmdline's frame is untouched).
	for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
		if vim.api.nvim_win_is_valid(win) and vim.api.nvim_win_get_config(win).relative == "" then
			local buf = vim.api.nvim_win_get_buf(win)
			local str = build(buf)
			vim.api.nvim_set_option_value("statusline", str, { win = win })
		end
	end
end

local function apply_highlights()
	local generated = require("hugo.custom.unified.generated")
	local palette = generated[vim.o.background] or generated[generated.mode]
	local c = palette.colors

	-- Mode indicators, bold: insert green and visual red come from the
	-- palette; #ffdd00 has no palette token, it is the spec's CursorLineNr
	-- yellow for normal mode
	vim.api.nvim_set_hl(0, "StatusLineInsert", { fg = c.green, bold = true })
	vim.api.nvim_set_hl(0, "StatusLineNormal", { fg = "#ffdd00", bold = true })
	vim.api.nvim_set_hl(0, "StatusLineVisual", { fg = c.red, bold = true })

	-- Active file name: bold and white
	vim.api.nvim_set_hl(0, "StatusLineFile", { fg = c.fg, bold = true })

	-- Unsaved dot, same green as the tabline's
	vim.api.nvim_set_hl(0, "StatusLineModified", { fg = c.green })

	-- Directory and attached LSPs: dimmed gray -- the same bright_black
	-- the tabline dims inactive buffers with (spec 2.5)
	vim.api.nvim_set_hl(0, "StatusLineDim", { fg = c.bright_black })
end

apply_highlights()

vim.api.nvim_create_autocmd("ColorScheme", {
	callback = apply_highlights,
})

-- Rebuild on everything the string depends on, but not on every keystroke:
-- InsertLeave refreshes the modified dot after insert edits and BufWritePost
-- clears it after saving. RecordingEnter/Leave keep the macro indicator exact.
vim.api.nvim_create_autocmd({
	"ModeChanged",
	"BufEnter",
	"BufWinEnter",
	"BufNew",
	"BufFilePost",
	"BufWritePost",
	"FileType",
	"WinEnter",
	"WinNew",
	"TabEnter",
	"InsertLeave",
	"DiagnosticChanged",
	"LspAttach",
	"LspDetach",
	"DirChanged",
	"RecordingEnter",
}, { callback = rebuild })

-- BufDelete fires before the buffer is really gone and RecordingLeave fires
-- while the register is still set; schedule the rebuild so it never runs
-- mid-teardown (same lesson as the tabline).
vim.api.nvim_create_autocmd({ "BufDelete", "BufWipeout", "RecordingLeave" }, {
	callback = function()
		vim.schedule(rebuild)
	end,
})

rebuild()
