return {
	-- Defer the catalog until this client starts; resolving all enabled
	-- servers must not load Schemastore at startup.
	before_init = function(_, config)
		config.settings = config.settings or {}
		config.settings.yaml = config.settings.yaml or {}
		config.settings.yaml.schemas = require("schemastore").yaml.schemas()
	end,
	settings = {
		yaml = {
			format = {
				enable = true,
				singleQuote = true,
				printWidth = 120,
			},
			hover = true,
			completion = true,
			validate = true,
			schemaStore = {
				enable = false,
				url = "",
			},
		},
	},
}
