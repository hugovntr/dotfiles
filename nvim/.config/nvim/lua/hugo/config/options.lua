-- Leader and local leader; must be set before plugins load
vim.g.mapleader = " "
vim.g.maplocalleader = " "

-- Keyboard-only setup
vim.opt.mouse = ""

vim.opt.clipboard = "unnamedplus"

-- 2-space indentation
vim.opt.tabstop = 2
vim.opt.shiftwidth = 2
vim.opt.softtabstop = 2
vim.opt.expandtab = true
vim.opt.smartindent = true

-- `-` counts as part of a word, so `foo-bar` is one word (kebab-case names)
vim.opt.iskeyword:append("-")

-- Hybrid line numbers: the cursor line shows its real number,
-- lines above and below show their distance from it
vim.opt.number = true
vim.opt.relativenumber = true

vim.opt.cursorline = true
vim.opt.wrap = false
vim.opt.scrolloff = 10
vim.opt.sidescrolloff = 8

-- Always on, so text doesn't jump when git or diagnostic marks appear
vim.opt.signcolumn = "yes"

-- Maximize vertical space
vim.opt.cmdheight = 0
vim.opt.laststatus = 3

-- Rounded borders on every float
vim.opt.winborder = "rounded"

vim.opt.pumheight = 10

-- Matching brackets flash
vim.opt.showmatch = true
vim.opt.matchtime = 2

vim.opt.title = true

-- Diagonal `/` fill in the empty diff areas
vim.opt.fillchars:append({ diff = "/" })

-- Case-insensitive search unless a capital letter is typed
vim.opt.ignorecase = true
vim.opt.smartcase = true

-- `:find` also searches subfolders
vim.opt.path:append("**")

-- `:` completion
vim.opt.wildmode = "longest:full,full"
vim.opt.wildignore:append({ "*/node_modules/*", "*.o", "*.obj", "*.pyc", "*/*venv/*" })

vim.opt.swapfile = false
vim.opt.writebackup = false

-- Persistent undo: survives closing the file
local undodir = vim.fn.expand("~/.cache/nvim/undodir")
if vim.fn.isdirectory(undodir) == 0 then
	vim.fn.mkdir(undodir, "p")
end
vim.opt.undodir = undodir
vim.opt.undofile = true

-- Snappier timings
vim.opt.updatetime = 300
vim.opt.timeoutlen = 500
vim.opt.ttimeoutlen = 0

-- `:split` opens below the current window, `:vsplit` to the right
vim.opt.splitright = true
vim.opt.splitbelow = true

-- Folds come from Treesitter; foldlevel 99 means everything starts unfolded,
-- and new splits inherit these window-local options
vim.wo.foldmethod = "expr"
vim.wo.foldexpr = vim.treesitter.foldexpr
vim.o.foldlevel = 99

-- ui2 message UI: short messages go to a corner popup, long output to a
-- scrollable page, command output and prompts stay in the cmdline
require("vim._core.ui2").enable({
	msg = {
		targets = {
			-- Command output goes to the cmdline, whatever its kind
			typed_cmd = "cmd",
			-- Long output goes to the page
			emsg = "pager",
			echoerr = "pager",
			lua_error = "pager",
			rpc_error = "pager",
			list_cmd = "pager",
			verbose = "pager",
			shell_cmd = "pager",
			shell_err = "pager",
			shell_out = "pager",
			shell_ret = "pager",
			progress = "pager",
			-- Search and completion messages stay in the cmdline
			search_count = "cmd",
			search_cmd = "cmd",
			completion = "cmd",
			wildlist = "cmd",
			confirm = "cmd",
			-- Everything else (short messages) goes to the corner popup
			default = "msg",
		},
		msg = { height = 0.3 }, -- corner popup: at most 30% of the screen
		pager = { height = 0.5 }, -- page: at most half the screen
	},
})

-- Corner popup messages are gone after 5 seconds; Enter moves the expanded
-- cmdline into the page
vim.opt.messagesopt:append({ timeout = "5000", pager = "<CR>" })
