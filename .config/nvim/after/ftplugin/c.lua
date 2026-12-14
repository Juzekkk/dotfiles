-- C
vim.bo.shiftwidth = 4
vim.bo.tabstop = 4
vim.bo.expandtab = true

-- clangd knows the other translation unit; this is the standard switch key.
vim.keymap.set("n", "<leader>ch", "<cmd>LspClangdSwitchSourceHeader<CR>",
  { buffer = true, desc = "Switch source/header" })
