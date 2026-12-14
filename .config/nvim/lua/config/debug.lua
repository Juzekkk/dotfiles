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
  -- console output and the REPL survive the program exiting. <F5> clears it;
  -- see the <F5> section below. Set this to true instead if you would rather
  -- the view closed by itself the moment the program ends -- then <F5> has
  -- nothing left to clear and goes straight to starting the next run.
  -- Other values: "keep_terminal", "open_term", false.
  auto_toggle = "open",
})

--------------------------------------------------------------------------------
-- What <F5> does, and what happens when the program exits
--------------------------------------------------------------------------------
-- <F5> is one key with three jobs, picked from what is currently on screen:
--
--   a session is running   continue -- resume from the breakpoint
--   the run has finished   clear    -- close the view, wipe the repl and the
--   but its output is up              program output, leaving the file buffer
--   nothing is open        start    -- a new session
--
-- So a run reads: F5 start, F5 F5 continue, program exits, read the output,
-- F5 clear. Output outliving the program is deliberate: a console that
-- disappears on exit cannot show you the last thing it printed.
local dap = require("dap")

-- The buffers nvim-dap itself creates. Names are stable: `[dap-repl]` (with a
-- `-N` suffix once a second session exists) and `[dap-terminal] <config>`.
-- dap-view's own scratch buffers are left alone -- they are unlisted, so they
-- do not clutter anything, and dap-view recreates them when it next opens.
local function dap_buffers()
  local found = {}
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_valid(buf) then
      local name = vim.api.nvim_buf_get_name(buf)
      if name:find("%[dap%-repl") or name:find("%[dap%-terminal") then
        table.insert(found, buf)
      end
    end
  end
  return found
end

vim.api.nvim_create_user_command("DebugClear", function()
  pcall(require("dap-view").close)
  pcall(dap.repl.close)
  for _, buf in ipairs(dap_buffers()) do
    -- force: the terminal buffer counts as modified and would refuse to go
    pcall(vim.api.nvim_buf_delete, buf, { force = true })
  end
end, { desc = "Debug: close the UI and wipe the program output" })

vim.api.nvim_create_user_command("DebugContinue", function()
  if dap.session() then
    dap.continue() -- resume; dap.continue is also what starts a session
  elseif #dap_buffers() > 0 then
    vim.cmd("DebugClear")
  else
    dap.continue()
  end
end, { desc = "Debug: continue, start, or clear the last run" })

-- When the debuggee exits, the adapter sends `exited` and normally `terminated`
-- straight after -- the second one is what actually ends the session. Not every
-- adapter sends it. A session left hanging makes the next <F5> resume a dead
-- program instead of starting a fresh run, so end it here and be sure.
-- vim.schedule, because `terminated` may still be in flight on this tick.
dap.listeners.after.event_exited["myconfig"] = function()
  vim.schedule(function()
    if dap.session() then
      pcall(dap.terminate)
    end
  end)
end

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
