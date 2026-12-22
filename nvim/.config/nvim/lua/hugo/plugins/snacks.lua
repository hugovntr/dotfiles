-- folke/snacks.nvim: quality-of-life modules (spec 2.6). Later steps switch
-- on further integrations here; everything not named stays disabled.
--
-- Note: snacks.setup() enables EVERY module listed in its opts (an omitted
-- `enabled` counts as true), so modules that must stay off are either left
-- out entirely or set `enabled = false` explicitly.

-- The count never changes during a session: read vim.pack's lock file (~0.1ms)
-- instead of vim.pack.get(), which re-validates every plugins (~400ms) and
-- stalls the dashboard each render.
local function plugin_count()
	local ok, n = pcall(function()
		local f = vim.fn.stdpath("config") .. "/nvim-pack-lock.json"
		local lock = vim.json.decode(table.concat(vim.fn.readfile(f), "\n"))
		local c = 0
		for _ in pairs(lock.plugins or {}) do
			c = c + 1
		end
		return c
	end)
	return ok and n or 0
end

-- Snacks' built-in Startup section requires lazy.nvim's stats module. This
-- config uses vim.pack, so use the same footer without that dependency when
-- lazy.nvim is not installed.
local function startup_section()
	if pcall(require, "lazy.stats") then
		return require("snacks.dashboard").sections.startup()
	end
	local n = plugin_count()
	return {
		align = "center",
		text = {
			{ string.format("⚡ Neovim loaded %d plugins in %.0fms", n, Hugo.startup_ms or 0), hl = "footer" },
		},
	}
end

require("snacks").setup({
	-- image viewer over the Kitty graphics protocol (kitty/wezterm/ghostty);
	-- the protocol is the module's native backend, nothing else to pick
	image = { enabled = true },

	-- indent guides plus the current scope, rendered as chunks; both limited
	-- to the current window, chunk ends drawn with "─" instead of ">"
	indent = {
		enabled = true,
		scope = {
			priority = 200,
			only_current = true,
		},
		chunk = {
			enabled = true,
			priority = 200,
			only_current = true,
			char = {
				arrow = "─",
			},
		},
	},

	-- custom sign column: marks and signs on the left, folds and git on the
	-- right; open folds are shown and their icons take the Git Signs
	-- highlight. Replaces the plain sign column of config/options.lua.
	statuscolumn = {
		enabled = true,
		left = { "mark", "sign" },
		right = { "fold", "git" },
		folds = {
			open = true,
			git_hl = true,
		},
	},

	-- dashboard (spec 2.8): only the sections listed there are enabled.
	dashboard = {
		enabled = true,
		width = 80,
		preset = {
			-- Snacks' session section only detects lazy.nvim plugins. Keep the
			-- default keys and replace only `s` with a direct persistence action.
			-- Snacks installs these mappings with buffer=self.buf, so `s` is
			-- dashboard-local and cannot clash with mappings in other buffers.
			keys = {
				{ icon = " ", key = "f", desc = "Find File", action = ":lua Snacks.dashboard.pick('files')" },
				{ icon = " ", key = "n", desc = "New File", action = ":ene | startinsert" },
				{ icon = " ", key = "g", desc = "Find Text", action = ":lua Snacks.dashboard.pick('live_grep')" },
				{ icon = " ", key = "r", desc = "Recent Files", action = ":lua Snacks.dashboard.pick('oldfiles')" },
				{
					icon = " ",
					key = "c",
					desc = "Config",
					action = ":lua Snacks.dashboard.pick('files', {cwd = vim.fn.stdpath('config')})",
				},
				{ icon = " ", key = "s", desc = "Restore Session", action = ":lua require('persistence').load()" },
				{ icon = "󰒲 ", key = "L", desc = "Lazy", action = ":Lazy", enabled = package.loaded.lazy ~= nil },
				{ icon = " ", key = "q", desc = "Quit", action = ":qa" },
			},
		},
		sections = {
			{ section = "keys", gap = 1, padding = 1 },
			{ icon = "  ", title = "Recent Files", section = "recent_files", indent = 2, padding = 1 },
			{ icon = " ", title = "Projects", section = "projects", indent = 2, padding = 1 },
			{
				icon = " ",
				title = "Git Status",
				section = "terminal",
				enabled = function()
					return Snacks.git.get_root() ~= nil
				end,
				cmd = "git status --short --branch --renames",
				height = 5,
				padding = 1,
				-- Cache lifetime, not a command timeout (five minutes).
				ttl = 5 * 60,
				indent = 2,
			},
			-- vim.pack has no lazy.stats; startup_section provides a fallback.
			startup_section,
		},
	},

	-- picker (spec 3.1): the keymaps live in keymaps.lua; the hidden-file
	-- behaviour for files/grep is source config, so it lives here
	picker = {
		enabled = true,

		-- spec 2.7: every picker opens in normal mode -- focus lands on the
		-- list window, <Esc> closes it right away and `i` starts typing
		focus = "list",

		-- spec 2.7: vim.ui.select (LSP code actions, oil's sort picker, ...)
		-- opens as a picker float instead of a numbered cmdline inputlist
		ui_select = true,

		sources = {
			files = { hidden = true },
			grep = { hidden = true },
		},

		-- spec 2.7: JKLM navigation inside the floats -- `l` goes down,
		-- replacing the default `j` (mapped to a no-op so the builtin
		-- cursor-down, which the list tracks via CursorMoved, cannot slide
		-- the selection either). Key specs without `mode` are normal-mode
		-- only, so `j`/`l` stay ordinary filter characters while typing.
		-- To keep the default `j`-down as well, use ["j"] = "list_down".
		win = {
			input = {
				keys = {
					["j"] = function() end,
					["l"] = "list_down",
				},
			},
			list = {
				keys = {
					["j"] = function() end,
					["l"] = "list_down",
				},
			},
		},
	},

	-- smooth scrolling off: scrolling stays instant (spec 2.6)
	scroll = { enabled = false },
})
