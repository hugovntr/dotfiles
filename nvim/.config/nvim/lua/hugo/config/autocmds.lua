-- Yanked text flashes briefly
vim.api.nvim_create_autocmd("TextYankPost", {
	callback = function()
		vim.hl.hl_op()
	end,
})

-- Only the active window shows the cursor line
vim.api.nvim_create_autocmd("WinEnter", {
	callback = function()
		vim.wo.cursorline = true
	end,
})

vim.api.nvim_create_autocmd("WinLeave", {
	callback = function()
		vim.wo.cursorline = false
	end,
})
