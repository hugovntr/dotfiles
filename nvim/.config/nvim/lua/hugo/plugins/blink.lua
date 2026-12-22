-- Step 5.4: completion with blink.cmp, pinned to the stable "v1" branch
-- in init.lua (main is v2: author-flagged "under active development with
-- many breaking changes", and it needs a second native plugin,
-- saghen/blink.lib; every detail of the spec maps 1:1 onto v1's schema).
--
-- "Every LSP from 5.1 gets blink's completion capabilities" needs no
-- config here: blink's plugin/blink-cmp.lua merges
-- get_lsp_capabilities() into vim.lsp.config('*') at startup, so every
-- server picks the capabilities up when it starts.

-- Kind icons from the shared icon set (spec 2.2): mini.icons' "lsp"
-- category, keyed by the lowercased LSP CompletionItemKind name. Kinds
-- mini.icons cannot serve are left unset, so blink's built-in glyph
-- survives the deep merge for those.
local kind_icons = {}
for kind in pairs(vim.lsp.protocol.CompletionItemKind) do
	-- the protocol table is bidirectional (Text = 1 and 1 = "Text");
	-- only the name keys are kind names. MiniIcons.get returns the glyph
	-- as its first return value.
	if type(kind) == "string" then
		local glyph = MiniIcons.get("lsp", kind:lower())
		if glyph then
			kind_icons[kind] = glyph
		end
	end
end

-- lspconfig names this server emmet_language_server, while blink v1's
-- built-in Emmet penalty recognizes emmet_ls/emmet-language-server. Handle
-- all three names here so the penalty and ordering also work with lspconfig.
local function is_emmet(item)
	return item.client_name == "emmet_language_server"
		or item.client_name == "emmet_ls"
		or item.client_name == "emmet-language-server"
end

require("blink.cmp").setup({
	sources = {
		-- spec order (identical to blink's default, stated explicitly)
		default = { "lsp", "path", "snippets", "buffer" },
		providers = {
			lsp = {
				transform_items = function(_, items)
					for _, item in ipairs(items) do
						if is_emmet(item) then
							-- Assignment is idempotent because blink transforms the
							-- accumulated item list again as responses arrive.
							item.score_offset = -6
						end
					end
					return items
				end,
			},
		},
	},

	appearance = {
		nerd_font_variant = "mono", -- spec; also blink's default
		kind_icons = kind_icons,
	},

	fuzzy = {
		-- spec; also blink's default: rust matcher, warning + lua fallback
		-- when the binary is unavailable
		implementation = "prefer_rust_with_warning",

		-- Prebuilt binaries download from GitHub releases. vim.pack pins
		-- the *branch* (v1), whose tip sits a few commits past the latest
		-- tag, so blink's exact-tag inference finds nothing; "v*" makes
		-- the downloader resolve the latest v1.x release instead
		-- (documented way to track releases from a non-tag checkout).
		prebuilt_binaries = { force_version = "v*" },

		-- Put Emmet after other LSP items before the normal score and
		-- sort_text comparisons. A function is required here: "emmet_ls"
		-- is not a valid named sort, and lspconfig's server name differs.
		sorts = {
			function(a, b)
				if not a.client_name or not b.client_name or a.client_name == b.client_name then
					return nil
				end
				local a_emmet, b_emmet = is_emmet(a), is_emmet(b)
				if a_emmet == b_emmet then
					return nil
				end
				return not a_emmet
			end,
			"score",
			"sort_text",
		},
	},

	completion = {
		accept = {
			auto_brackets = { enabled = true }, -- spec; also the default
		},

		documentation = {
			auto_show = true, -- spec: docs pop up
			auto_show_delay_ms = 200,
		},

		ghost_text = { enabled = false }, -- spec: off; also the default

		menu = {
			draw = {
				-- Treesitter-colorize menu labels. Only the "lsp" source
				-- has code as label text; the spec does not enumerate
				-- sources, and the renderer no-ops without a parser.
				treesitter = { "lsp" },
			},
		},
	},

	keymap = {
		-- The 'default' preset maps no <CR>, so Enter never auto-accepts
		-- (the 'cmdline' preset doesn't either). User keys overwrite the
		-- preset's per-key entries; everything else keeps preset defaults.
		preset = "default",

		["<C-n>"] = { "select_next" },
		["<C-p>"] = { "select_prev" },
		["<Tab>"] = { "select_and_accept", "fallback" },
		["<C-f>"] = { "snippet_forward", "fallback" },
		["<C-b>"] = { "snippet_backward", "fallback" },
	},

	cmdline = {
		completion = {
			menu = { auto_show = true }, -- spec: opens by itself (default: cmdwin only)
			list = { selection = { preselect = false } }, -- spec: nothing preselected

			-- Strict reading of the global "ghost text is off" bullet;
			-- blink's cmdline mode would otherwise enable it.
			ghost_text = { enabled = false },
		},
	},
})
