-- Markdown
vim.opt_local.wrap = true
vim.opt_local.linebreak = true -- break on spaces, not mid-word
vim.opt_local.breakindent = true -- wrapped list items stay indented
vim.opt_local.conceallevel = 2 -- required by render-markdown
vim.bo.shiftwidth = 2
vim.bo.tabstop = 2

-- Move by screen line, or a long paragraph is a single jump
vim.keymap.set("n", "j", "gj", { buffer = true })
vim.keymap.set("n", "k", "gk", { buffer = true })
