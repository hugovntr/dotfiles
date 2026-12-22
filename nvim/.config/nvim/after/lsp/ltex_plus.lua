return {
	-- the old config's on_attach here required an 'ltex-utils' module that
	-- exists nowhere (it would error on every attach); dropped, not ported
	settings = {
		ltex = {
			language = "en-US",
			checkFrequency = "save",
			additionalRules = {
				enablePickyRules = false,
				motherTongue = "en-US",
			},
		},
	},
}
