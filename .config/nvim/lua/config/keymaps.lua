--------------------------------------------------------------------------------
-- keymaps.lua
--------------------------------------------------------------------------------
-- DEFINES: every global keymap, and nothing else. No logic lives here; a key
-- that does something complicated calls a command defined in the file that
-- owns that behaviour (:DiagCycle in lsp.lua, :Mason, :RustLsp, ...).
--
-- Every map has a `desc`. That is not decoration: which-key, <leader>fk and
-- `:map` all read it, so a description is what makes this config teach itself.
--
-- Keymaps NOT here, because they have to be buffer-local:
--   LSP           lsp.lua, in the LspAttach autocmd
--   git hunks     editor.lua, in gitsigns on_attach
--   per language  after/ftplugin/<ft>.lua
--
-- Forgotten where a key came from?   :verbose nmap <leader>ff
--------------------------------------------------------------------------------
local map = vim.keymap.set
local fzf = require("fzf-lua")

--------------------------------------------------------------------------------
-- Basics
--------------------------------------------------------------------------------
-- Esc closes a popup if one is open, and clears the search highlight if not.
-- Floats opened by gK and :Mason survive cursor movement on purpose, and
-- Neovim only maps q INSIDE a float's own buffer, so without this the only
-- way out is to step into the window first.
map("n", "<Esc>", function()
  local current = vim.api.nvim_get_current_win()
  local closed = false
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    -- Skip the window we are standing in, or Esc would close the popup you
    -- stepped into to read.
    if win ~= current and vim.api.nvim_win_get_config(win).relative ~= "" then
      pcall(vim.api.nvim_win_close, win, false)
      closed = true
    end
  end
  if not closed then
    vim.cmd("nohlsearch")
  end
end, { desc = "Close popup, or clear search highlight" })
map("n", "<leader>w", "<cmd>write<CR>", { desc = "Write" })
map("n", "<leader>q", "<cmd>bdelete<CR>", { desc = "Close buffer" })

map("n", "<C-h>", "<C-w>h", { desc = "Window left" })
map("n", "<C-j>", "<C-w>j", { desc = "Window down" })
map("n", "<C-k>", "<C-w>k", { desc = "Window up" })
map("n", "<C-l>", "<C-w>l", { desc = "Window right" })

map("n", "<S-h>", "<cmd>bprevious<CR>", { desc = "Previous buffer" })
map("n", "<S-l>", "<cmd>bnext<CR>", { desc = "Next buffer" })

--------------------------------------------------------------------------------
-- Editing
--------------------------------------------------------------------------------
map("n", "<A-j>", "<cmd>m .+1<CR>==", { desc = "Move line down" })
map("n", "<A-k>", "<cmd>m .-2<CR>==", { desc = "Move line up" })
map("v", "<A-j>", ":m '>+1<CR>gv=gv", { desc = "Move selection down" })
map("v", "<A-k>", ":m '<-2<CR>gv=gv", { desc = "Move selection up" })
map("v", "<", "<gv", { desc = "Indent left, keep selection" })
map("v", ">", ">gv", { desc = "Indent right, keep selection" })
map("v", "<leader>p", [["_dP]], { desc = "Paste over without losing the register" })

--------------------------------------------------------------------------------
-- Find  (<leader>f)
--------------------------------------------------------------------------------
map("n", "<C-p>", fzf.files, { desc = "Find file" })
map("n", "<leader>ff", fzf.files, { desc = "Files" })
map("n", "<leader>fg", fzf.live_grep, { desc = "Grep project" })
map("n", "<leader>fw", fzf.grep_cword, { desc = "Grep word under cursor" })
map("n", "<leader>fb", fzf.buffers, { desc = "Buffers" })
map("n", "<leader>fo", fzf.oldfiles, { desc = "Recent files" })
map("n", "<leader>fz", fzf.zoxide, { desc = "Zoxide directories" })
map("n", "<leader>fr", fzf.resume, { desc = "Resume last search" })
map("n", "<leader><leader>", fzf.global, { desc = "Files, buffers and symbols at once" })

-- The two that make this config self-documenting.
map("n", "<leader>fk", fzf.keymaps, { desc = "Search my keymaps" })
map("n", "<leader>fh", fzf.helptags, { desc = "Search help" })

map("n", "<leader>e", "<cmd>NvimTreeToggle<CR>", { desc = "File tree" })
map("n", "<leader>E", "<cmd>NvimTreeFindFile<CR>", { desc = "Reveal file in tree" })

--------------------------------------------------------------------------------
-- Code  (<leader>c)
--------------------------------------------------------------------------------
-- Rename, references, implementation, code action and type definition are
-- Neovim defaults: grn grr gri gra grt. See :help lsp-defaults.
map("n", "<leader>cf", function()
  require("conform").format({ async = true, lsp_format = "fallback" })
end, { desc = "Format buffer" })

map("n", "<leader>cd", function()
  local root = vim.fs.root(0, { ".git", "Cargo.toml", "pyproject.toml", "compile_commands.json" })
  if not root then
    return vim.notify("No project root above this file", vim.log.levels.WARN)
  end
  vim.cmd.cd(root)
  vim.notify("cwd: " .. root)
end, { desc = "cd to project root" })

--------------------------------------------------------------------------------
-- Diagnostics  (<leader>x)
--------------------------------------------------------------------------------
-- ]d and [d jump between diagnostics; both are Neovim defaults.
map("n", "<leader>xx", fzf.diagnostics_document, { desc = "This file" })
map("n", "<leader>xX", fzf.diagnostics_workspace, { desc = "Whole project" })
map("n", "<leader>xl", vim.diagnostic.open_float, { desc = "Line diagnostics" })

--------------------------------------------------------------------------------
-- Git  (<leader>g)
--------------------------------------------------------------------------------
map("n", "<leader>gs", fzf.git_status, { desc = "Status" })
map("n", "<leader>gb", fzf.git_branches, { desc = "Branches" })
map("n", "<leader>gc", fzf.git_commits, { desc = "Commits" })
map("n", "<leader>gC", fzf.git_bcommits, { desc = "Commits touching this file" })

--------------------------------------------------------------------------------
-- Debug  (<leader>d)
--------------------------------------------------------------------------------
local dap = require("dap")
local dv = require("dap-view")

-- One key, three jobs: continue a running session, clear what a finished run
-- left on screen, or start a new one. The logic lives in debug.lua.
map("n", "<F5>", "<cmd>DebugContinue<CR>", { desc = "Debug: continue / start / clear" })
map("n", "<F9>", dap.toggle_breakpoint, { desc = "Debug: breakpoint" })
map("n", "<F10>", dap.step_over, { desc = "Debug: step over" })
map("n", "<F11>", dap.step_into, { desc = "Debug: step into" })
map("n", "<S-F11>", dap.step_out, { desc = "Debug: step out" })

map("n", "<leader>db", dap.toggle_breakpoint, { desc = "Breakpoint" })
map("n", "<leader>dB", function()
  vim.ui.input({ prompt = "Breakpoint condition: " }, function(c)
    if c then
      dap.set_breakpoint(c)
    end
  end)
end, { desc = "Conditional breakpoint" })
map("n", "<leader>dc", "<cmd>DebugContinue<CR>", { desc = "Continue / start / clear" })
map("n", "<leader>dt", dap.terminate, { desc = "Terminate" })
map("n", "<leader>dq", "<cmd>DebugClear<CR>", { desc = "Clear UI and program output" })
map("n", "<leader>du", dv.toggle, { desc = "Toggle debug UI" })
map("n", "<leader>de", dv.add_expr, { desc = "Watch expression" })
map("n", "<leader>dl", fzf.dap_breakpoints, { desc = "List breakpoints" })

--------------------------------------------------------------------------------
-- Toggle  (<leader>t)
--------------------------------------------------------------------------------
map("n", "<leader>td", "<cmd>DiagCycle<CR>", { desc = "Diagnostics: float / inline / off" })
map("n", "<leader>tD", "<cmd>DiagToggle<CR>", { desc = "Diagnostics on/off" })
map("n", "<leader>tk", "<cmd>DocsToggle<CR>", { desc = "Docs popup on cursor hold" })
map("n", "<leader>tf", "<cmd>FormatToggle<CR>", { desc = "Format on save" })
map("n", "<leader>tb", "<cmd>Gitsigns toggle_current_line_blame<CR>", { desc = "Inline git blame" })
map("n", "<leader>th", function()
  vim.lsp.inlay_hint.enable(not vim.lsp.inlay_hint.is_enabled({ bufnr = 0 }), { bufnr = 0 })
end, { desc = "Inlay hints" })
map("n", "<leader>ts", function()
  vim.g.completion_enabled = vim.g.completion_enabled == false
  if not vim.g.completion_enabled then
    require("blink.cmp").hide()
  end
  vim.notify("Completion: " .. (vim.g.completion_enabled and "on" or "off"))
end, { desc = "Completion" })
map("n", "<leader>tw", function()
  vim.wo.wrap = not vim.wo.wrap
  vim.notify("Line wrap: " .. (vim.wo.wrap and "on" or "off"))
end, { desc = "Line wrap" })
map("n", "<leader>tm", function()
  require("render-markdown").buf_toggle()
end, { desc = "Markdown: rendered / raw" })

--------------------------------------------------------------------------------
-- Terminal
--------------------------------------------------------------------------------
-- A floating terminal in twenty lines, instead of a plugin. Works for any TUI.
local function float_term(cmd)
  local buf = vim.api.nvim_create_buf(false, true)
  local win = vim.api.nvim_open_win(buf, true, {
    relative = "editor",
    width = math.floor(vim.o.columns * 0.9),
    height = math.floor(vim.o.lines * 0.9),
    row = math.floor(vim.o.lines * 0.05),
    col = math.floor(vim.o.columns * 0.05),
    border = vim.g.ui_border,
  })
  vim.fn.jobstart(cmd, {
    term = true,
    on_exit = function()
      pcall(vim.api.nvim_win_close, win, true)
      pcall(vim.api.nvim_buf_delete, buf, { force = true })
      vim.cmd.checktime() -- reload buffers the command changed underneath us
    end,
  })
  vim.cmd.startinsert()
end

map("n", "<leader>gg", function()
  float_term("lazygit")
end, { desc = "LazyGit" })
map("n", "<leader>T", function()
  float_term(vim.o.shell)
end, { desc = "Terminal" })
map("t", "<C-\\><C-n>", [[<C-\><C-n>]], { desc = "Leave terminal mode" })

--------------------------------------------------------------------------------
-- Help for this config
--------------------------------------------------------------------------------
-- Generates the help tags on first use, so a fresh clone does not greet you
-- with "E149: Sorry, no help for myconfig".
map("n", "<leader>?", function()
  if not pcall(vim.cmd.help, "myconfig") then
    vim.cmd("helptags " .. vim.fn.stdpath("config") .. "/doc")
    vim.cmd.help("myconfig")
  end
end, { desc = "Help for this config" })
