-- Delete and change without copying (black hole register)
vim.keymap.set("n", "dw", '"_dw', { desc = "Delete word forward without copying" })
vim.keymap.set("n", "db", '"_db', { desc = "Delete word backwards without copying" })
vim.keymap.set("n", "dd", '"_dd', { desc = "Delete without copying" })
vim.keymap.set("n", "d", '"_d', { desc = "Delete without copying" })
vim.keymap.set("n", "cw", '"_cw', { desc = "Change word without copying" })

-- x/xx keep the original yanking behavior of d/dd: the rhs is the builtin
-- operator, which the black hole remaps above never intercept, so whatever
-- they delete lands in the unnamed register (restorable with p)
vim.keymap.set({ "n", "v" }, "x", "d", { desc = "Delete character, yanked" })
vim.keymap.set({ "n", "v" }, "xx", "dd", { desc = "Delete line, yanked" })

-- Increment and decrement numbers
vim.keymap.set("n", "+", "<C-a>", { desc = "Increment numbers" })
vim.keymap.set("n", "-", "<C-x>", { desc = "Decrement numbers" })

-- Splits
vim.keymap.set("n", "sd", "<Cmd>vsplit<CR>", { desc = "Open vertical split" })
vim.keymap.set("n", "sf", "<Cmd>split<CR>", { desc = "Open horizontal split" })
vim.keymap.set("n", "sq", "<Cmd>close<CR>", { desc = "Close current split but keep the buffer open" })

-- Buffers (spec 2.4; core commands, no plugin involved)
vim.keymap.set("n", "<C-p>", "<Cmd>bprevious<CR>", { desc = "Previous buffer" })
vim.keymap.set("n", "<C-n>", "<Cmd>bnext<CR>", { desc = "Next buffer" })

-- Insert mode
vim.keymap.set("i", "<M-BS>", "<C-w>", { desc = "Delete previous word in insert mode" })

-- Move lines
vim.keymap.set("n", "<M-l>", "<Cmd>m .+1<CR>", { desc = "Move line down by 1" })
vim.keymap.set("n", "<M-k>", "<Cmd>m .-2<CR>", { desc = "Move line up by 1" })

-- Save buffer (<Cmd> works from insert mode too, without the cmdline flash)
vim.keymap.set({ "n", "i" }, "<M-s>", "<Cmd>write<CR>", { desc = "Save buffer" })

-- Move selected lines in visual mode.
-- <Esc> leaves visual mode so the '< '> marks get set, then <Cmd> runs the move
-- with an explicit range. A ":" rhs works too, but it briefly enters cmdline
-- mode, which flashes the cmdline UI and jostles the cursor. <Cmd> alone is not
-- enough: it never leaves visual mode, so the marks stay stale and lines land
-- in the wrong place (E16 for K).
vim.keymap.set("v", "L", "<Esc><Cmd>'<,'>m '>+1<CR>gv=gv", { desc = "Move selected line down by 1" })
vim.keymap.set("v", "K", "<Esc><Cmd>'<,'>m '<-2<CR>gv=gv", { desc = "Move selected line up by 1" })

-- Navigation: HJKL becomes JKLM (AZERTY hand positioning)
vim.keymap.set("n", "j", "h", { desc = "Left" })
vim.keymap.set("n", "k", "gk", { desc = "Display line navigation up" })
vim.keymap.set("n", "l", "gj", { desc = "Display line navigation down" })
vim.keymap.set("n", "m", "l", { desc = "Right" })
-- k is natively "up" in visual/select, so only the other three need remapping
vim.keymap.set({ "v", "s" }, "j", "h", { desc = "Left" })
vim.keymap.set({ "v", "s" }, "l", "j", { desc = "Down" })
vim.keymap.set({ "v", "s" }, "m", "l", { desc = "Right" })

-- kl exits insert mode. Not mapped in visual/select: `k` there would wait out
-- timeoutlen before moving up, and <Esc> already exits those modes naturally
vim.keymap.set("i", "kl", "<Esc>", { desc = "Exit mode" })

-- Clear search highlights
vim.keymap.set("n", "<Esc><Esc>", "<Cmd>nohlsearch<CR>", { desc = "Clear highlights" })

-- Incremental selection (spec 1.8): prefer Treesitter when a parser exists,
-- otherwise use the LSP's selection ranges. <C-d> covers normal, visual, and
-- operator-pending modes so repeated parent selection can continue after
-- select_parent enters visual mode; '-' is visual mode (x, not select mode).
vim.keymap.set({ "n", "x", "o" }, "<C-d>", function()
	if vim.treesitter.get_parser(nil, nil, { error = false }) then
		require("vim.treesitter._select").select_parent(vim.v.count1)
	else
		vim.lsp.buf.selection_range(vim.v.count1)
	end
end, { desc = "Select parent Treesitter node or outer LSP selection" })

vim.keymap.set("x", "-", function()
	if vim.treesitter.get_parser(nil, nil, { error = false }) then
		require("vim.treesitter._select").select_child(vim.v.count1)
	else
		vim.lsp.buf.selection_range(-vim.v.count1)
	end
end, { desc = "Select child Treesitter node or inner LSP selection" })

-- Copy paths for agents (spec 6.1): current file + cursor line into the
-- clipboard register, with the copied text echoed in a notification. Normal
-- mode only -- the spec marks <leader>cc as "visual only", implying these
-- run from the cursor position
local function copy_path_for_agent(absolute)
	local bufname = vim.api.nvim_buf_get_name(0)
	if bufname == "" then
		vim.notify("No file name to copy", vim.log.levels.WARN)
		return
	end
	-- ":." is cwd-relative (../.. prefixes if the file lives outside cwd);
	-- absolute keeps the buffer's full name untouched
	local path = absolute and bufname or vim.fn.fnamemodify(bufname, ":.")
	local text = ("%s#L%d"):format(path, vim.fn.line("."))
	vim.fn.setreg("+", text)
	vim.notify(text, vim.log.levels.INFO)
end

vim.keymap.set("n", "<leader>yf", function()
	copy_path_for_agent(false)
end, { desc = "Copy file path relative to cwd, with #L<line>" })
vim.keymap.set("n", "<leader>yp", function()
	copy_path_for_agent(true)
end, { desc = "Copy absolute file path, with #L<line>" })

-- Copy the visual selection as a Markdown code block (spec 6.2):
--
--     ```tsx filename="proj/app.tsx" line=5-8
--     -- line 5
--     ...
--     ```
--
-- Line-based: whole lines from the 'v' mark to the cursor even for charwise
-- selections (code blocks want lines); a reversed selection is normalized.
-- Single-line selections get line=N, ranges line=N-M. filename is the
-- cwd-relative path ("[No Name]" when the buffer has no file). Use the
-- fence-language aliases for the JavaScript/TypeScript filetypes; an empty
-- filetype still gets a space before the attributes. Silent copy: the spec
-- ties notifications to 6.1 only.
local fence_languages = {
	javascript = "js",
	javascriptreact = "jsx",
	typescript = "ts",
	typescriptreact = "tsx",
}

vim.keymap.set("v", "<leader>cc", function()
	local first, last = vim.fn.line("v"), vim.fn.line(".")
	if first > last then
		first, last = last, first
	end
	local bufname = vim.api.nvim_buf_get_name(0)
	local path = bufname ~= "" and vim.fn.fnamemodify(bufname, ":.") or "[No Name]"
	local line = first == last and ("%d"):format(first) or ("%d-%d"):format(first, last)
	local info = ('filename="%s" line=%s'):format(path, line)
	local filetype = vim.bo.filetype
	local language = fence_languages[filetype] or filetype
	local prefix = language ~= "" and (language .. " ") or " "
	local block = { "```" .. prefix .. info }
	vim.list_extend(block, vim.api.nvim_buf_get_lines(0, first - 1, last, false))
	block[#block + 1] = "```"
	vim.fn.setreg("+", table.concat(block, "\n"))
end, { desc = "Copy selection as Markdown code block" })

-- Open the nearest project-definition file in a centered float (spec 6.2).
-- vim.fs.find walks upward from the current file's directory (cwd for
-- unnamed buffers), nearest match first and, within one directory, in list
-- order -- so language manifests outrank build files (package.json before
-- Makefile at the same level). Matching is exact and case-sensitive, so both
-- common Justfile spellings are included for case-sensitive filesystems.
-- The float shows the file's content in a read-only nofile scratch buffer
-- (filetype set for highlighting; bufhidden wipes it on close); q or
-- <Esc> closes it. Border comes from the global `winborder = "rounded"`.
local project_manifests = {
	"package.json",
	"pyproject.toml",
	"go.mod",
	"Cargo.toml",
	"deno.json",
	"requirements.txt",
	"Makefile",
	"Justfile",
	"justfile",
}

vim.keymap.set("n", "<leader>j", function()
	local bufname = vim.api.nvim_buf_get_name(0)
	local start_dir = bufname ~= "" and vim.fn.fnamemodify(bufname, ":h") or vim.fn.getcwd()
	local found = vim.fs.find(project_manifests, { upward = true, path = start_dir })
	if #found == 0 then
		vim.notify(("No project definition file found above %s"):format(start_dir), vim.log.levels.WARN)
		return
	end
	local file = found[1]
	local buf = vim.api.nvim_create_buf(false, false)
	vim.api.nvim_buf_set_lines(buf, 0, -1, false, vim.fn.readfile(file))
	vim.bo[buf].buftype = "nofile"
	vim.bo[buf].bufhidden = "wipe"
	vim.bo[buf].swapfile = false
	vim.bo[buf].modified = false
	vim.bo[buf].modifiable = false
	vim.bo[buf].filetype = vim.filetype.match({ filename = file }) or ""
	local width = math.floor(vim.o.columns * 0.8)
	local height = math.floor(vim.o.lines * 0.8)
	local win = vim.api.nvim_open_win(buf, true, {
		relative = "editor",
		width = width,
		height = height,
		row = math.floor((vim.o.lines - height) / 2),
		col = math.floor((vim.o.columns - width) / 2),
		style = "minimal",
		title = " " .. vim.fn.fnamemodify(file, ":~") .. " ",
		title_pos = "center",
	})
	local function close_float()
		vim.api.nvim_win_close(win, true)
	end
	for _, key in ipairs({ "q", "<Esc>" }) do
		vim.keymap.set("n", key, close_float, { buffer = buf, nowait = true, desc = "Close the float" })
	end
end, { desc = "Open nearest project definition file in a centered float" })
