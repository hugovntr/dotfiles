-- folke/persistence.nvim (spec 3.3): save sessions on exit and restore them
-- from the dashboard. Share the previous config's state directory so existing
-- sessions remain available when using NVIM_APPNAME=nvim-new.
local previous_state = vim.fn.stdpath("state"):gsub("nvim%-new$", "nvim")
require("persistence").setup({
	dir = previous_state .. "/sessions/",
})
