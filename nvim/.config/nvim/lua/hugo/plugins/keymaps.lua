-- Keymaps that use plugins; this file is required last so every plugin is
-- set up before its keys are mapped.
--
-- Directions follow the AZERTY JKLM layout: j=left, k=up, l=down, m=right
-- (smart-splits.nvim, spec 2.4). Note <C-m> shares its keycode (0x0D) with
-- <CR>, so normal-mode Enter also moves right — same as the previous config,
-- where normal-mode Enter was unused.
local splits = require("smart-splits")

-- Navigate between splits
vim.keymap.set("n", "<C-j>", splits.move_cursor_left, { desc = "Focus split left" })
vim.keymap.set("n", "<C-k>", splits.move_cursor_up, { desc = "Focus split up" })
vim.keymap.set("n", "<C-l>", splits.move_cursor_down, { desc = "Focus split down" })
vim.keymap.set("n", "<C-m>", splits.move_cursor_right, { desc = "Focus split right" })

-- Resize splits
vim.keymap.set("n", "<C-M-j>", splits.resize_left, { desc = "Resize split left" })
vim.keymap.set("n", "<C-M-k>", splits.resize_up, { desc = "Resize split up" })
vim.keymap.set("n", "<C-M-l>", splits.resize_down, { desc = "Resize split down" })
vim.keymap.set("n", "<C-M-m>", splits.resize_right, { desc = "Resize split right" })

-- Treesitter textobjects (spec 4.1). The main branch has no keymaps option;
-- these are the select/swap mappings from the previous configuration.
local ts_select = require("nvim-treesitter-textobjects.select")
local ts_swap = require("nvim-treesitter-textobjects.swap")

local select_objects = {
	{ "a=", "@assignment.outer", "Select outer part of assignment" },
	{ "i=", "@assignment.inner", "Select inner part of assignment" },
	{ "j=", "@assignment.lhs", "Select left part of assignment" },
	{ "m=", "@assignment.rhs", "Select right part of assignment" },
	{ "aa", "@parameter.outer", "Select outer part of a parameter/argument" },
	{ "ia", "@parameter.inner", "Select inner part of a parameter/argument" },
	{ "ac", "@conditional.outer", "Select outer part of a conditional" },
	{ "ic", "@conditional.inner", "Select inner part of a conditional" },
}
for _, object in ipairs(select_objects) do
	vim.keymap.set({ "x", "o" }, object[1], function()
		ts_select.select_textobject(object[2])
	end, { desc = object[3] })
end

vim.keymap.set("n", "<leader>na", function()
	ts_swap.swap_next("@parameter.inner")
end, { desc = "Swap parameter/argument with next" })
vim.keymap.set("n", "<leader>nm", function()
	ts_swap.swap_next("@function.outer")
end, { desc = "Swap function with next" })
vim.keymap.set("n", "<leader>pa", function()
	ts_swap.swap_previous("@parameter.inner")
end, { desc = "Swap parameter/argument with previous" })
vim.keymap.set("n", "<leader>pm", function()
	ts_swap.swap_previous("@function.inner")
end, { desc = "Swap function with previous" })

-- Delete the current buffer without disrupting the window layout (snacks).
-- Snacks.bufdelete() is callable directly (the module resolves lazily and
-- has no setup gate), so snacks.lua stays untouched.
vim.keymap.set("n", "qq", function()
	Snacks.bufdelete()
end, { desc = "Delete buffer without disrupting layout" })

-- Picker (snacks, spec 3.1). Hidden-file behaviour for files/grep comes from
-- the source config in snacks.lua; leader is Space (spec 1.2).
vim.keymap.set("n", "<leader>sf", function()
	Snacks.picker.files()
end, { desc = "Search files, including hidden ones" })
vim.keymap.set("n", "<leader>sg", function()
	Snacks.picker.grep()
end, { desc = "Grep in files, including hidden ones" })
vim.keymap.set("n", "<leader>sr", function()
	Snacks.picker.recent()
end, { desc = "Search recent files/buffers" })
vim.keymap.set("n", "<leader>sd", function()
	Snacks.picker.diagnostics()
end, { desc = "List diagnostics" })
vim.keymap.set("n", "<leader>ds", function()
	Snacks.picker.lsp_symbols()
end, { desc = "Search document symbols" })
vim.keymap.set("n", "<leader>ws", function()
	Snacks.picker.lsp_workspace_symbols()
end, { desc = "Search workspace symbols" })
vim.keymap.set("n", "<leader>n", function()
	Snacks.picker.notifications()
end, { desc = "Notification history" })
vim.keymap.set("n", "<leader>b", function()
	Snacks.picker.buffers()
end, { desc = "List buffers" })

-- File explorer (oil, spec 3.2): toggle a float with live preview (the
-- preview follows the cursor by oil's default). From inside oil the same
-- key closes it again — toggle_float detects the oil window. "q" inside oil
-- is mapped in oil.lua; "-" (parent dir) is an oil default.
vim.keymap.set("n", "<C-e>", function()
	require("oil").toggle_float(nil, { preview = {} })
end, { desc = "Toggle oil file explorer float" })
