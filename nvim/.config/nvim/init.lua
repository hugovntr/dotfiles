local start = vim.uv.hrtime()
vim.loader.enable()

Hugo = require("hugo.utils")

require("hugo.config.options")
require("hugo.config.keymaps")
require("hugo.config.autocmds")
require("hugo.config.commands")
require("hugo.config.markdown")
require("hugo.plugins")

Hugo.startup_ms = (vim.uv.hrtime() - start) / 1e6
