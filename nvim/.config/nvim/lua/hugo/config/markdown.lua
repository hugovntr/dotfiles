-- Markdown authoring: the <leader>m* keymaps, buffer-local for the markdown
-- filetype (spec 7). Pure text manipulation -- nothing here touches how the
-- buffer displays: no concealment, no icons, no virtual text. mdformat via
-- conform (spec 5.6) normalizes structure on save (bullet markers, ordered
-- numbering, table alignment), so these keys only need to make fast in-place
-- edits.
--
-- Every toggle is a state flipper: the key wraps when the text is plain and
-- unwraps when the marker is already there. "Already wrapped" is a string
-- check -- the marker sits just outside the selection, or the selection
-- carries its own. Each invocation applies its edits through a single
-- nvim_buf_set_lines() call, so one toggle is one undo step.
--
-- The cursor keeps the character it sat on through every toggle: insertions
-- before it shift it right, removals before it shift it left, and when the
-- character itself is removed it lands on the last character of the content.
-- Pressing the same key again flips the marker straight back.
--
-- Region sources:
--   * Visual mode: the live selection, via the documented recipe
--     getregionpos(getpos("v"), getpos(".")) -- the "v" mark tracks the
--     selection start while Visual mode is active (vimfn.txt).
--   * Normal mode: emphasis/code/wiki act on the word under the cursor (a
--     temporary "yiw" yank exposes the '[ /'] marks; the unnamed register is
--     restored and autocmds are suppressed so the internal yank leaves no
--     trace). List/checkbox act on the current line.

local api = vim.api

-- Leave Visual mode and place the cursor ({row, 0-based byte column}, per
-- nvim_win_set_cursor()'s (1,0) byte indexing). The <Esc> goes in with the
-- "nx" flags so it is processed synchronously right here -- exiting first
-- and setting the cursor afterwards in Normal mode avoids positions that
-- only exist inside Visual mode (one-past-the-end columns) being clamped
-- when the mode flips. The "n" flag (no remap) also keeps an <Esc><Esc>
-- mapping from demanding a second <Esc>. The column is clamped to the line
-- extent because Normal mode cannot sit past the last character.
local function exit_visual(cursor)
	local mode = vim.fn.mode()
	if mode == "v" or mode == "V" or mode == "\22" then
		api.nvim_feedkeys(api.nvim_replace_termcodes("<Esc>", true, true, true), "nx", false)
	end
	if cursor then
		local line = api.nvim_buf_get_lines(0, cursor[1] - 1, cursor[1], false)[1] or ""
		local col = math.max(0, math.min(cursor[2], math.max(#line - 1, 0)))
		api.nvim_win_set_cursor(0, { cursor[1], col })
	end
end

-- Inclusive region {r1, c1, r2, c2} (1-based byte columns) of the current
-- Visual selection, or nil outside Visual mode.
local function visual_region()
	local mode = vim.fn.mode()
	if mode ~= "v" and mode ~= "V" and mode ~= "\22" then
		return nil
	end
	-- One [start, end] pair per selected line; positions are
	-- [bufnum, lnum, col, off] (vimfn.txt getregionpos).
	local segs = vim.fn.getregionpos(vim.fn.getpos("v"), vim.fn.getpos("."), { type = mode })
	if #segs == 0 then
		return nil
	end
	-- Normalize direction: bottom-up selections may come back reversed.
	local s, e = segs[1][1], segs[#segs][2]
	if s[2] > e[2] or (s[2] == e[2] and s[3] > e[3]) then
		s, e = segs[#segs][2], segs[1][1]
	end
	-- Inclusive end column: a nonzero end offset marks the first cell that is
	-- NOT part of the selection (getregionpos docs), so back off one. Then
	-- clamp to the end line's extent (selections ending at EOL).
	local c2 = e[4] == 0 and e[3] or e[3] - 1
	local last = #api.nvim_buf_get_lines(0, e[2] - 1, e[2], false)[1]
	if c2 > last then
		c2 = last
	end
	if c2 < s[3] then
		return nil
	end
	return { s[2], s[3], e[2], c2 }
end

-- Word under the cursor as an inclusive region, via a temporary "yiw" yank
-- whose '[ /'] marks give the word's extent. On a punctuation char, <cword>
-- can still be non-empty (the next word) and "iw" selects the punctuation
-- alone, so those chars toggle as single-char regions. The sentinel register
-- catches the empty-yank case (an empty line, say), where the marks would
-- otherwise be stale.
local function word_region()
	if vim.fn.expand("<cword>") == "" then
		return nil
	end
	local reg, regtype = vim.fn.getreg('"'), vim.fn.getregtype('"')
	vim.fn.setreg('"', "\1")
	vim.cmd("silent noautocmd normal! yiw")
	local yanked = vim.fn.getreg('"')
	local s, e = vim.fn.getpos("'["), vim.fn.getpos("']")
	vim.fn.setreg('"', reg, regtype)
	if yanked == "\1" then
		return nil
	end
	-- "']" points at the last yanked character; like getregionpos() ends, a
	-- nonzero offset means the position sits one past it.
	local c2 = e[4] == 0 and e[3] or e[3] - 1
	return { s[2], s[3], e[2], c2 }
end

-- Line span for line-based operations: Visual selection rows, or the current
-- line in Normal mode.
local function line_span()
	local mode = vim.fn.mode()
	if mode == "v" or mode == "V" or mode == "\22" then
		local segs = vim.fn.getregionpos(vim.fn.getpos("v"), vim.fn.getpos("."), { type = mode })
		local lo, hi = math.huge, -math.huge
		for _, seg in ipairs(segs) do
			local r = seg[1][2]
			if r < lo then
				lo = r
			end
			if r > hi then
				hi = r
			end
		end
		return lo, hi
	end
	local l = vim.fn.line(".")
	return l, l
end

-- Toggle a marker (**, *, ~~, `) around the region. Multi-line selections get
-- the marker on the first line's selection start and the last line's
-- selection end (Markdown emphasis may span lines). Blockwise selections
-- follow the same first/last-line rule.
--
-- The cursor keeps the character it sat on: text inserted before it shifts
-- it right, text removed before it shifts it left, and when the character
-- itself is removed (unwrapping a selection that carries its own markers,
-- with the cursor on one of them) it lands on the last character of the
-- content. Pressing the same key again therefore flips the marker straight
-- back, without navigating.
local function toggle_emphasis(marker)
	-- Capture the cursor before the region helpers run: word_region()'s "yiw"
	-- leaves the cursor at the start of the yanked word (nvim 0.13), and the
	-- reference point must be where the cursor actually was when the key fired.
	local crow, ccol = api.nvim_win_get_cursor(0)[1], api.nvim_win_get_cursor(0)[2]
	local region = visual_region() or word_region()
	if not region then
		return
	end
	local r1, c1, r2, c2 = region[1], region[2], region[3], region[4]
	local lines = api.nvim_buf_get_lines(0, r1 - 1, r2, false)
	local mlen = #marker
	local o1, o2 = c1 - 1, c2 - 1
	local first = lines[1]
	local branch -- "wrap", "outside", or "inside"
	if #lines == 1 then
		local line = first
		local sel = line:sub(c1, c2)
		-- Marker just outside the selection...
		local outside =
			c1 > mlen and line:sub(c1 - mlen, c1 - 1) == marker and line:sub(c2 + 1, c2 + mlen) == marker
		-- ...or carried by the selection itself.
		local inside = #sel > 2 * mlen and sel:sub(1, mlen) == marker and sel:sub(-mlen) == marker
		if outside then
			lines[1] = line:sub(1, c1 - mlen - 1) .. sel .. line:sub(c2 + mlen + 1)
			branch = "outside"
		elseif inside then
			lines[1] = line:sub(1, c1 - 1) .. sel:sub(mlen + 1, -mlen - 1) .. line:sub(c2 + 1)
			branch = "inside"
		else
			lines[1] = line:sub(1, c1 - 1) .. marker .. sel .. marker .. line:sub(c2 + 1)
			branch = "wrap"
		end
	else
		local last = lines[#lines]
		if c1 > mlen and first:sub(c1 - mlen, c1 - 1) == marker and last:sub(c2 + 1, c2 + mlen) == marker then
			-- markers sit just outside the selection
			lines[1] = first:sub(1, c1 - mlen - 1) .. first:sub(c1)
			lines[#lines] = last:sub(1, c2) .. last:sub(c2 + mlen + 1)
			branch = "outside"
		elseif
			c2 > mlen
			and first:sub(c1, c1 + mlen - 1) == marker
			and last:sub(c2 - mlen + 1, c2) == marker
		then
			-- the selection's own edges carry the markers
			lines[1] = first:sub(1, c1 - 1) .. first:sub(c1 + mlen)
			lines[#lines] = last:sub(1, c2 - mlen)
			branch = "inside"
		else
			lines[1] = first:sub(1, c1 - 1) .. marker .. first:sub(c1)
			lines[#lines] = last:sub(1, c2) .. marker .. last:sub(c2 + 1)
			branch = "wrap"
		end
	end
	api.nvim_buf_set_lines(0, r1 - 1, r2, false, lines)
	if crow == r1 then
		-- The first line's edit happens at the selection start.
		if branch == "wrap" then
			if ccol >= o1 then
				ccol = ccol + mlen
			end
		elseif branch == "outside" then
			-- The marker removed before the cursor shifts it left; the cursor
			-- sits inside the selection, so its character survives.
			if ccol >= o1 then
				ccol = ccol - mlen
			end
		elseif branch == "inside" then
			local survives
			if r2 == r1 then
				-- Both markers are removed on this line.
				survives = ccol >= o1 + mlen and ccol <= o2 - mlen
			else
				-- Only the leading marker is removed on the first line.
				survives = ccol >= o1 + mlen
			end
			if survives then
				ccol = ccol - mlen
			elseif r2 == r1 then
				-- The cursor sat on a removed marker: last content character.
				ccol = o2 - 2 * mlen
			else
				-- The first line ran to its end; its content lost the marker.
				ccol = #first - 1 - mlen
			end
		end
	elseif crow == r2 and r2 > r1 and branch == "inside" then
		-- The last line's trailing marker removal may have eaten the cursor.
		if ccol > o2 - mlen then
			ccol = o2 - mlen
		end
	end
	exit_visual({ crow, ccol })
end

-- Toggle "- " list markers on the current line / each line of the selection.
-- Ordered lists are left alone: mdformat renumbers them on save. Blank lines
-- are skipped.
local function toggle_list()
	local r1, r2 = line_span()
	local lines = api.nvim_buf_get_lines(0, r1 - 1, r2, false)
	local changed = false
	for i, line in ipairs(lines) do
		local indent, rest = line:match("^(%s*)(.*)$")
		if rest ~= "" and not rest:match("^%d+[.)]") then
			if rest:match("^%- ") then
				lines[i] = indent .. rest:match("^%- +(.*)$")
			elseif rest == "-" then
				lines[i] = indent
			else
				lines[i] = indent .. "- " .. rest
			end
			changed = true
		end
	end
	if changed then
		api.nvim_buf_set_lines(0, r1 - 1, r2, false, lines)
	end
	exit_visual(nil)
end

-- Toggle "- [ ]" / "- [x]" checkboxes on the current line / each line of the
-- selection; a plain "- " list item gains an empty checkbox. Other lines are
-- left alone.
local function toggle_checkbox()
	local r1, r2 = line_span()
	local lines = api.nvim_buf_get_lines(0, r1 - 1, r2, false)
	local changed = false
	for i, line in ipairs(lines) do
		local indent, rest = line:match("^(%s*)(.*)$")
		if rest:match("^%- ") then
			local state, text = rest:match("^%- %s*%[(.)%]%s*(.*)$")
			if state then
				local box = state == " " and "x" or " "
				lines[i] = indent .. "- [" .. box .. "]" .. (text ~= "" and (" " .. text) or "")
			else
				lines[i] = indent .. "- [ ] " .. rest:match("^%- +(.*)$")
			end
			changed = true
		end
	end
	if changed then
		api.nvim_buf_set_lines(0, r1 - 1, r2, false, lines)
	end
	exit_visual(nil)
end

-- Wrap/unwrap "[[wiki link]]" around the region. Wiki targets cannot span
-- lines, so multi-line selections are left alone (the mode is still exited).
-- The cursor keeps the character it sat on, like the emphasis toggles, so
-- the same key flips the brackets straight back.
local function toggle_wiki_link()
	-- Capture the cursor before the region helpers run (see toggle_emphasis).
	local crow, ccol = api.nvim_win_get_cursor(0)[1], api.nvim_win_get_cursor(0)[2]
	local region = visual_region() or word_region()
	if not region then
		return
	end
	local r1, c1, r2, c2 = region[1], region[2], region[3], region[4]
	if r1 ~= r2 then
		-- Wiki targets cannot span lines; leave the text alone but still
		-- complete the mode, like every other <leader>m* key.
		exit_visual(nil)
		return
	end
	local line = api.nvim_buf_get_lines(0, r1 - 1, r1, false)[1]
	local sel = line:sub(c1, c2)
	local o1, o2 = c1 - 1, c2 - 1
	local new, branch
	if c1 > 2 and line:sub(c1 - 2, c1 - 1) == "[[" and line:sub(c2 + 1, c2 + 2) == "]]" then
		-- Selection sits inside [[...]]: strip the brackets.
		new = line:sub(1, c1 - 3) .. sel .. line:sub(c2 + 3)
		branch = "outside"
	elseif #sel > 4 and sel:sub(1, 2) == "[[" and sel:sub(-2) == "]]" then
		-- Selection carries its own brackets.
		new = line:sub(1, c1 - 1) .. sel:sub(3, -3) .. line:sub(c2 + 1)
		branch = "inside"
	else
		new = line:sub(1, c1 - 1) .. "[[" .. sel .. "]]" .. line:sub(c2 + 1)
		branch = "wrap"
	end
	api.nvim_buf_set_lines(0, r1 - 1, r1, false, { new })
	if branch == "wrap" then
		if ccol >= o1 then
			ccol = ccol + 2
		end
	elseif branch == "outside" then
		if ccol >= o1 then
			ccol = ccol - 2
		end
	elseif ccol >= o1 + 2 and ccol <= o2 - 2 then
		-- Past the removed leading brackets: keep the character.
		ccol = ccol - 2
	else
		-- The cursor sat on a removed bracket: last content character.
		ccol = o2 - 4
	end
	exit_visual({ crow, ccol })
end

-- Detect the language of a code snippet from distinctive content tokens, using
-- Lua patterns (no word boundaries or alternation -- %s/%w/%d classes only).
-- Returns a language id, or nil when nothing is confident: the fence then stays
-- bare rather than risk a wrong tag. Error counts are useless here (permissive
-- parsers score 0 on foreign code), so this keys on tokens that are unique to
-- one language: Lua's `local`/`elseif`, Go's `:=`/`func`, Python's `def`/`elif`,
-- Bash's shebang/`$var`, and so on.
local function detect_language(text)
	-- A shebang names its interpreter outright.
	local shebang = text:match("^#![^\n]*")
	if shebang then
		if shebang:find("python") then
			return "python"
		elseif shebang:find("node") then
			return "javascript"
		elseif shebang:find("lua") then
			return "lua"
		elseif shebang:find("bash") or shebang:find("sh") or shebang:find("zsh") or shebang:find("dash") then
			return "bash"
		end
		-- Unknown interpreter: fall through to token scoring.
	end

	-- Each pattern is {lua_pattern, weight}; a leading ^ anchors it to a line
	-- start (checked per line), otherwise it may match anywhere in the text.
	local detectors = {
		{
			lang = "lua",
			pats = { { "local%s", 3 }, { "elseif", 3 }, { "function", 1 }, { "nil", 1 } },
		},
		{
			lang = "python",
			pats = {
				{ "def%s", 3 },
				{ "elif", 3 },
				{ "self%.", 2 },
				{ "__%a+__", 2 },
				{ "import%s", 1 },
				{ "print%s*%(", 1 },
			},
		},
		{
			lang = "javascript",
			pats = {
				{ "=>", 3 },
				{ "===", 2 },
				{ "!==", 2 },
				{ "console%.log", 3 },
				{ "module%.exports", 3 },
				{ "const%s", 1 },
				{ "let%s", 1 },
				{ "var%s", 1 },
				{ "function%s*%w*%(", 1 },
			},
		},
		{
			-- TypeScript: bare type annotations score low so YAML "key: string"
			-- ties and stays bare; structural keywords score high.
			lang = "typescript",
			pats = {
				{ ":%s*string", 2 },
				{ ":%s*number", 2 },
				{ ":%s*boolean", 2 },
				{ ":%s*void", 2 },
				{ ":%s*any", 2 },
				{ ":%s*unknown", 2 },
				{ "interface%s", 3 },
				{ "type%s+%w+%s*=", 3 },
				{ "enum%s", 2 },
				{ "implements%s", 2 },
			},
		},
		{
			lang = "go",
			pats = {
				{ ":=", 4 },
				{ "func%s", 3 },
				{ "fmt%.", 3 },
				{ "package%s", 2 },
				{ "import%s\"", 1 },
				{ "%[%]%w", 2 },
			},
		},
		{
			lang = "bash",
			pats = {
				{ "echo%s", 2 },
				{ "%$%w", 2 },
				{ "%$[%?#@]", 2 },
				{ "export%s", 2 },
				{ "%[%[", 2 },
				{ "done", 1 },
				{ "then", 1 },
			},
		},
		{
			lang = "c",
			pats = {
				{ "#include", 3 },
				{ "int%s+main", 3 },
				{ "printf%s*%(", 2 },
				{ "#define", 2 },
				{ "struct%s", 1 },
				{ "typedef", 1 },
			},
		},
		{
			lang = "json",
			pats = { { "^%s*{", 2 }, { "\"%a+\"%s*:", 2 }, { "^%s*%[", 1 } },
		},
		{
			lang = "yaml",
			pats = { { "%w+%s*:%s", 2 }, { "^%s*%-%s", 2, true }, { "^%-%-%-", 2, true }, { "^%s*#", 1, true } },
		},
		{
			lang = "toml",
			pats = { { "^%s*%[[%w_]+%s*%]", 3, true }, { "%w+%s*=%s", 1 } },
		},
		{
			lang = "html",
			pats = { { "<!DOCTYPE", 3 }, { "<html", 3 }, { "<body", 2 }, { "<div", 2 }, { "</%a+>", 2 } },
		},
		{
			lang = "dockerfile",
			pats = {
				{ "^FROM%s", 3, true },
				{ "^RUN%s", 2, true },
				{ "^COPY%s", 2, true },
				{ "^CMD%s", 2, true },
				{ "^ENTRYPOINT", 2, true },
				{ "^WORKDIR", 2, true },
				{ "^ENV%s", 2, true },
				{ "^ARG%s", 2, true },
			},
		},
	}

	local function score(pats)
		local total = 0
		for _, p in ipairs(pats) do
			local pat, weight, anchored = p[1], p[2], p[3]
			if anchored then
				for line in text:gmatch("[^\n]*") do
					if line:find(pat) then
						total = total + weight
						break
					end
				end
			elseif text:find(pat) then
				total = total + weight
			end
		end
		return total
	end

	local best_lang, best_score, second_score = nil, 0, 0
	for _, det in ipairs(detectors) do
		local s = score(det.pats)
		if s > best_score then
			second_score = best_score
			best_score = s
			best_lang = det.lang
		elseif s > second_score then
			second_score = s
		end
	end

	-- Need a confident, clear winner; a tie or a weak match leaves the fence bare.
	if not best_lang or best_score < 3 or best_score <= second_score then
		return nil
	end
	return best_lang
end

-- Toggle a fenced code block around the selected lines (or the current line
-- in Normal mode). The selection is a code block when a fence line sits above
-- it and a bare fence below; otherwise it gets wrapped in fences. The cursor
-- keeps its character: the fence line added or removed above shifts it by one
-- row, its column is untouched.
local function toggle_code_block()
	local r1, r2 = line_span()
	-- Cursor before the edit: {row, 0-based byte column}.
	local crow, ccol = api.nvim_win_get_cursor(0)[1], api.nvim_win_get_cursor(0)[2]
	local total = api.nvim_buf_line_count(0)
	-- Lines just above and below the selection (buffer rows r1-1 and r2+1).
	local above = r1 > 1 and api.nvim_buf_get_lines(0, r1 - 2, r1 - 1, false)[1] or nil
	local below = r2 < total and api.nvim_buf_get_lines(0, r2, r2 + 1, false)[1] or nil
	local content = api.nvim_buf_get_lines(0, r1 - 1, r2, false)
	if above and above:match("^%s*```") and below and below:match("^%s*```%s*$") then
		-- Unwrap: drop the fence above and below, keep the content.
		api.nvim_buf_set_lines(0, r1 - 2, r2 + 1, false, content)
		if crow >= r1 then
			crow = crow - 1
		end
	else
		-- Wrap: a fence line above and a fence line below the content, tagged
		-- with the detected language when detection is confident.
		local lang = detect_language(table.concat(content, "\n"))
		local new = { lang and ("```" .. lang) or "```" }
		for _, l in ipairs(content) do
			new[#new + 1] = l
		end
		new[#new + 1] = "```"
		api.nvim_buf_set_lines(0, r1 - 1, r2, false, new)
		if crow >= r1 then
			crow = crow + 1
		end
	end
	exit_visual({ crow, ccol })
end

local maps = {
	{ "<leader>mb", function() toggle_emphasis("**") end, "Toggle bold" },
	{ "<leader>mi", function() toggle_emphasis("*") end, "Toggle italic" },
	{ "<leader>ms", function() toggle_emphasis("~~") end, "Toggle strikethrough" },
	{ "<leader>mc", function() toggle_emphasis("`") end, "Toggle inline code" },
	{ "<leader>mcc", toggle_code_block, "Toggle code block" },
	{ "<leader>ml", toggle_list, "Toggle list item" },
	{ "<leader>mt", toggle_checkbox, "Toggle checkbox" },
	{ "<leader>mw", toggle_wiki_link, "Toggle wiki link" },
}

vim.api.nvim_create_autocmd("FileType", {
	pattern = "markdown",
	callback = function()
		for _, map in ipairs(maps) do
			vim.keymap.set({ "n", "v" }, map[1], map[2], { buffer = true, desc = map[3] })
		end
	end,
})