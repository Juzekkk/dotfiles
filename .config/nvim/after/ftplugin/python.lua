-- Python
vim.bo.shiftwidth = 4
vim.bo.tabstop = 4
vim.bo.expandtab = true

-- Debug one test or class. Needs debugpy in the project environment; the
-- adapter itself is handled in lua/config/debug.lua.
vim.keymap.set("n", "<leader>dn", function()
  require("dap-python").test_method()
end, { buffer = true, desc = "Debug: test under cursor" })

vim.keymap.set("n", "<leader>df", function()
  require("dap-python").test_class()
end, { buffer = true, desc = "Debug: test class" })
