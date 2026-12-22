return {
	init_options = {
		typescript = {},
	},
	-- fixed from the old config: was `root_markets` (typo) nested
	-- inside settings, where root detection never reads it; moved to
	-- the top level. tbl_deep_extend treats lists as opaque values, so
	-- this replaces lspconfig's default list (which also had
	-- jsconfig.json); add it back here if wanted.
	root_markers = { "package.json", "tsconfig.json", ".git" },
}
