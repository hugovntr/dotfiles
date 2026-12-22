-- Step 5.6: user commands, in config/ per the spec. Required from the root
-- init.lua chain alongside the other config/ modules.

-- Toggle format-on-save for the CURRENT buffer. conform reads this flag in
-- its format_on_save function (plugins/format.lua) and skips the buffer
-- while it is set. Buffer-local: fresh buffers start enabled.
vim.api.nvim_create_user_command("ToggleFormat", function()
	local bufnr = vim.api.nvim_get_current_buf()
	local was_disabled = vim.b[bufnr].disable_format_on_save
	vim.b[bufnr].disable_format_on_save = not was_disabled
	vim.notify(
		("Format-on-save %s for this buffer"):format(was_disabled and "enabled" or "disabled"),
		vim.log.levels.INFO
	)
end, { desc = "Toggle format-on-save for the current buffer" })
