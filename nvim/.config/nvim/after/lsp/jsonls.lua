return {
	-- Load the catalog only when a JSON language client is about to start,
	-- rather than while every enabled LSP config is being resolved.
	before_init = function(_, config)
		config.settings = config.settings or {}
		config.settings.json = config.settings.json or {}
		config.settings.json.schemas = require("schemastore").json.schemas()
	end,
	settings = {
		json = {
			validate = { enable = true },
		},
	},
}
