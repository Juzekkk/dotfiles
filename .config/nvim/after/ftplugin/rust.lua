-- Rust: buffer-local keys from rustaceanvim.
-- <leader>r is the only prefix that exists just in .rs buffers.
local function map(lhs, cmd, desc)
  vim.keymap.set("n", lhs, cmd, { buffer = true, desc = desc })
end

map("<leader>rr", "<cmd>RustLsp runnables<CR>", "Runnables")
map("<leader>rd", "<cmd>RustLsp debuggables<CR>", "Debuggables")
map("<leader>rt", "<cmd>RustLsp testables<CR>", "Testables")
map("<leader>re", "<cmd>RustLsp explainError<CR>", "Explain error")
map("<leader>rD", "<cmd>RustLsp renderDiagnostic<CR>", "Full cargo diagnostic")
map("<leader>rm", "<cmd>RustLsp expandMacro<CR>", "Expand macro")
map("<leader>ro", "<cmd>RustLsp openDocs<CR>", "Open docs.rs for symbol")
map("<leader>rc", "<cmd>RustLsp openCargo<CR>", "Open Cargo.toml")

-- Richer than plain hover: signature plus the actions available on the symbol.
-- Press K twice to step into the window.
map("K", "<cmd>RustLsp hover actions<CR>", "Hover with actions")
map("<leader>ca", "<cmd>RustLsp codeAction<CR>", "Rust code action")
