--------------------------------------------------------------------------------
-- debug.lua
--------------------------------------------------------------------------------
-- DEFINES: the dap UI, gutter signs, and which interpreter debugs Python.
-- Keymaps are in keymaps.lua. Rust needs nothing here; see the note below.
--------------------------------------------------------------------------------

require("dap-view").setup({
  winbar = { default_section = "scopes" }, -- more useful than an empty watch list
  windows = { size = 0.3 }, -- fraction of screen height
  virtual_text = { enabled = true, position = "inline" },
  -- "open" opens the view on session start and never closes it on its own, so
  -- console output and the REPL survive the program exiting. Close it with
  -- <leader>du. Other values: true (open and close), "keep_terminal", false.
  auto_toggle = "open",
})

--------------------------------------------------------------------------------
-- Gutter signs
--------------------------------------------------------------------------------
-- Written as escapes, not literal characters. A glyph stripped in transit
-- leaves text = "" and the sign renders as nothing, which looks exactly like
-- a broken toggle_breakpoint. These are plain BMP shapes, so they render in
-- any monospace font. Check with :lua =vim.fn.sign_getdefined("DapBreakpoint")
vim.fn.sign_define("DapBreakpoint", { text = "\u{25CF}", texthl = "DiagnosticError" })
vim.fn.sign_define("DapBreakpointCondition", { text = "\u{25C6}", texthl = "DiagnosticWarn" })
vim.fn.sign_define("DapBreakpointRejected", { text = "\u{2716}", texthl = "Comment" })
vim.fn.sign_define("DapLogPoint", { text = "\u{25AA}", texthl = "DiagnosticInfo" })
vim.fn.sign_define("DapStopped", { text = "\u{25B6}", texthl = "DiagnosticWarn", linehl = "Visual" })

--------------------------------------------------------------------------------
-- Python
--------------------------------------------------------------------------------
-- TWO interpreters are involved, and mixing them up is the usual cause of
-- "command python3 of adapter python exited with 1":
--
--   adapter   runs debugpy itself, and needs debugpy importable. Chosen here.
--   debuggee  runs your code. dap-python finds it per session: $VIRTUAL_ENV,
--             then $CONDA_PREFIX, then venv/.venv/env under the project root.
--             Nothing to configure.
--
-- So the adapter must be something that definitely has debugpy, which is never
-- the project venv. dap-python special-cases two basenames:
--   "debugpy-adapter"  run the executable directly (uv tool install debugpy)
--   "uv"               run `uv run --with debugpy python -m debugpy.adapter`,
--                      which provisions debugpy on demand, installing nothing
local function adapter()
  if vim.fn.executable("debugpy-adapter") == 1 then
    return "debugpy-adapter"
  end
  if vim.fn.executable("uv") == 1 then
    return "uv"
  end
  return "python3" -- only works if `python3 -c "import debugpy"` succeeds
end

require("dap-python").setup(adapter())

--------------------------------------------------------------------------------
-- Rust and C
--------------------------------------------------------------------------------
-- Deliberately empty for Rust: rustaceanvim finds codelldb on PATH, builds the
-- target and supplies the configuration itself. Use :RustLsp debuggables.
--
-- codelldb is NOT a plain binary you can copy. Install it with
-- :MasonInstall codelldb, or unzip codelldb-linux-x64.vsix and symlink
-- extension/adapter/codelldb onto PATH, keeping the extracted tree: the binary
-- locates liblldb by walking up from its own path to lldb/lib/.
--
-- For C, add a dap.configurations.c entry pointing at codelldb when you need
-- it; there is no sensible default without knowing your build layout.
