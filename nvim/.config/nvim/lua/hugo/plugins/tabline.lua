-- Fully custom tabline: each split gets its own independent tabline.
-- 'winbar' is window-local (one per split); the global 'tabline' cannot be
-- set to a Lua function in this Neovim build, so the winbar strings are
-- re-rendered by the autocmds at the bottom of this file.
--
-- Every split's line lists ALL open (listed) buffers, in :ls order:
--
--   󰦪 bufA.txt 󰢱 src/util.lua 󰢱 lib/util.lua 󰈔 [No Name] ●
--
--   - the buffer the split displays: white text, icon in its filetype color
--     (mini.icons); every other buffer: icon and text dimmed
--   - unsaved buffers get a green dot wherever they appear
--   - names longer than 20 characters are cut to 17 + ellipsis
--   - buffers sharing a filename are prefixed by their parent directory,
--     which stays dimmed even when the buffer is active
--   - items are separated by 4 spaces
--   - the bar itself carries a 2-space x-padding on both edges

-- Cut names longer than 20 characters to 17 + ellipsis
local function shorten(label)
	if vim.fn.strchars(label) > 20 then
		return vim.fn.strcharpart(label, 0, 17) .. "…"
	end
	return label
end

local function label_for(buf)
	local name = vim.api.nvim_buf_get_name(buf)
	if name == "" then
		return "[No Name]"
	end
	-- Escape % so names like "100%.lua" survive winbar (statusline) parsing
	local label = shorten(vim.fn.fnamemodify(name, ":t"))
	return (label:gsub("%%", "%%%%"))
end

-- Build one buffer's segment; active = this split displays this buffer;
-- prefix = parent-dir name to show before the filename when another buffer
-- shares it ("" when there is nothing to prefix)
local function segment(buf, active, prefix)
	local text_hl = active and "TabLineActive" or "TabLineInactive"
	local icon, icon_hl = MiniIcons.get("filetype", vim.bo[buf].filetype)
	if not active then
		icon_hl = text_hl -- inactive buffers dim the icon too
	end

	local s = "%#" .. text_hl .. "#%#" .. icon_hl .. "#" .. icon .. " "
	if prefix ~= "" then
		-- the prefix stays dimmed even inside the active segment
		s = s .. "%#TabLineInactive#" .. (prefix:gsub("%%", "%%%%")) .. "/"
	end
	s = s .. "%#" .. text_hl .. "#" .. label_for(buf)
	if vim.bo[buf].modified then
		s = s .. " %#TabLineModified#●"
	end
	return s
end

-- Items are separated by 4 empty spaces
local SEP = string.rep(" ", 4)

-- 2-space x-padding around the bar itself (spec 2.3)
local PAD = string.rep(" ", 2)

local function refresh()
	-- NOTE: the filter key is 'buflisted' — getbufinfo() silently ignores
	-- unknown keys ('listed' returns EVERY buffer, listed or not)
	local listed = vim.fn.getbufinfo({ buflisted = 1 })

	-- buffers sharing a filename get their parent directory as a prefix,
	-- so two "util.lua" in different folders stay distinguishable
	local counts = {}
	for _, info in ipairs(listed) do
		local base = vim.fn.fnamemodify(vim.api.nvim_buf_get_name(info.bufnr), ":t")
		if base ~= "" then
			counts[base] = (counts[base] or 0) + 1
		end
	end

	for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
		-- Splits only: floats (e.g. tiny-cmdline's cmdline frame) are not
		-- part of the tabline, and touching them mid-teardown can error
		if vim.api.nvim_win_is_valid(win) and vim.api.nvim_win_get_config(win).relative == "" then
			local win_buf = vim.api.nvim_win_get_buf(win)
			local segs = {}
			for _, info in ipairs(listed) do
				local name = vim.api.nvim_buf_get_name(info.bufnr)
				local base = vim.fn.fnamemodify(name, ":t")
				local prefix = ""
				if counts[base] and counts[base] > 1 then
					prefix = vim.fn.fnamemodify(name, ":h:t")
					if prefix == "." then -- bare or "./"-relative names have no parent
						prefix = ""
					end
				end
				segs[#segs + 1] = segment(info.bufnr, info.bufnr == win_buf, prefix)
			end
			vim.api.nvim_set_option_value("winbar", PAD .. table.concat(segs, SEP) .. PAD, { win = win })
		end
	end
end

local function apply_highlights()
	local generated = require("hugo.custom.unified.generated")
	local palette = generated[vim.o.background] or generated[generated.mode]
	local c = palette.colors

	vim.api.nvim_set_hl(0, "TabLineActive", { fg = c.fg }) -- white text
	vim.api.nvim_set_hl(0, "TabLineInactive", { fg = c.bright_black }) -- dimmed
	vim.api.nvim_set_hl(0, "TabLineModified", { fg = c.green }) -- unsaved dot

	-- Transparent winbar background (theme requirement); keep the default fg
	for _, name in ipairs({ "WinBar", "WinBarNC" }) do
		local hl = vim.api.nvim_get_hl(0, { name = name, link = false })
		hl.bg = "none"
		vim.api.nvim_set_hl(0, name, hl)
	end
end

apply_highlights()

-- The global tab strip would duplicate the per-split tablines
vim.o.showtabline = 0

vim.api.nvim_create_autocmd("ColorScheme", {
	callback = apply_highlights,
})

-- Re-render on buffer/window/filetype changes and when insert mode ends or a
-- write clears the modified flag. Avoid TextChanged*: rebuilding every
-- keystroke is expensive, and the dot can be refreshed on InsertLeave instead.
-- No WinClosed here on purpose: re-rendering while tiny-cmdline closes its
-- cmdline frame re-enters its teardown (E36 "Not enough room" from ui2).
vim.api.nvim_create_autocmd({
	"BufAdd",
	"BufWinEnter",
	"BufFilePost",
	"BufWritePost",
	"FileType",
	"WinEnter",
	"WinNew",
	"TabEnter",
	"InsertLeave",
}, { callback = refresh })

-- BufDelete fires BEFORE the buffer is actually unlisted, so a synchronous
-- render inside the event would still show the dying buffer; schedule the
-- pass for after the command completes. Async also means it can never
-- interleave with tiny-cmdline's synchronous teardowns.
vim.api.nvim_create_autocmd("BufDelete", {
	callback = function()
		vim.schedule(refresh)
	end,
})

refresh()
