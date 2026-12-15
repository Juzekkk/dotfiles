--------------------------------------------------------------------------------
-- lsp.lua
--------------------------------------------------------------------------------
-- DEFINES: diagnostic appearance, mason, which servers run, what happens when
--          a server attaches, and the two commands that drive the toggles
--          (:DiagCycle and :DocsToggle).
--
-- Per-server settings are NOT here. They live in after/lsp/<name>.lua.
--
-- Troubleshooting:  :lsp   :checkhealth vim.lsp   :Mason
--------------------------------------------------------------------------------

--------------------------------------------------------------------------------
-- Diagnostics
--------------------------------------------------------------------------------
-- virtual_text and virtual_lines are set by :DiagCycle below, not here, so
-- there is exactly one place that owns them. vim.diagnostic.config() merges
-- per key, so setting them twice means the last writer silently wins.
vim.diagnostic.config({
  severity_sort = true,
  -- Never re-compute diagnostics mid-keystroke. This is Neovim's default, but
  -- it is the setting that decides whether squiggles and signs jump around
  -- under your hands while you type, so it is written down rather than
  -- inherited: diagnostics refresh when you leave insert mode.
  update_in_insert = false,
  float = { border = vim.g.ui_border, source = "if_many", max_width = 90 },
  signs = {
    text = {
      [vim.diagnostic.severity.ERROR] = "\u{2716}", -- heavy X
      [vim.diagnostic.severity.WARN] = "\u{25B2}", -- triangle
      [vim.diagnostic.severity.INFO] = "\u{25CF}", -- filled circle
      [vim.diagnostic.severity.HINT] = "\u{25CB}", -- hollow circle
    },
  },
})

--------------------------------------------------------------------------------
-- Mason: installs the server binaries
--------------------------------------------------------------------------------
-- mason.setup() prepends its own bin directory to Neovim's PATH, which is how
-- the `cmd` that nvim-lspconfig supplies for each server resolves.
--
--   :Mason                 browse and install interactively
--   :MasonInstall clangd   install one
--   :LspInstall            install a server for the current filetype
require("mason").setup({ ui = { border = vim.g.ui_border } })

require("mason-lspconfig").setup({
  -- Installed automatically on first start. Add a name here and restart.
  ensure_installed = { "lua_ls", "basedpyright", "ruff", "clangd" },

  -- Starts every server Mason installed, so there is no second list to keep
  -- in sync. rust_analyzer is excluded because rustaceanvim owns it, and two
  -- clients on one buffer break hover and code actions in confusing ways.
  --
  -- Note this only enables servers installed BY MASON. A server from your
  -- distro or from rustup has to be enabled by hand with vim.lsp.enable().
  automatic_enable = { exclude = { "rust_analyzer" } },
})

--------------------------------------------------------------------------------
-- Capabilities, for every server at once
--------------------------------------------------------------------------------
-- blink.cmp registers itself through its own plugin/ file, and vim.pack only
-- sources plugin/ directories after init.lua has finished. With `nvim file.py`
-- a server can start before that happens and never learn about snippet or
-- resolve support. Setting it here removes the race.
vim.lsp.config("*", {
  capabilities = require("blink.cmp").get_lsp_capabilities({}, true),
})

--------------------------------------------------------------------------------
-- Lua: types for the Neovim API while editing this config
--------------------------------------------------------------------------------
require("lazydev").setup({
  library = { { path = "${3rd}/luv/library", words = { "vim%.uv" } } },
})

--------------------------------------------------------------------------------
-- Rust: rustaceanvim
--------------------------------------------------------------------------------
-- Configured through this global, never through setup(). It attaches itself to
-- Rust buffers and starts rust-analyzer, which is why rust_analyzer is
-- excluded from Mason above.
--
-- Install rust-analyzer with `rustup component add rust-analyzer`, not Mason:
-- rustaceanvim deliberately ignores Mason's copy, because it is built with a
-- different toolchain than your project. It DOES pick up Mason's codelldb.
vim.g.rustaceanvim = {
  server = {
    default_settings = {
      ["rust-analyzer"] = {
        check = { command = "clippy", extraArgs = { "--no-deps" } },
        cargo = { allFeatures = true, buildScripts = { enable = true } },
        procMacro = { enable = true },
      },
    },
  },
  tools = {
    -- rustaceanvim replaces Neovim's hover handler with its own, and that one
    -- does not read vim.o.winborder. Without this, Rust hovers have no size
    -- cap and a big type signature covers the screen.
    float_win_config = {
      border = vim.g.ui_border,
      max_width = 90,
      max_height = 20,
      wrap = true, -- capping width without this clips lines instead of folding
    },
  },
}

--------------------------------------------------------------------------------
-- Per-buffer behaviour
--------------------------------------------------------------------------------
-- Neovim 0.11+ already maps the LSP verbs, and they are documented in
-- :help lsp-defaults, so this config does not redefine them:
--
--   grn  rename        grr  references      gri  implementation
--   gra  code action   grt  type definition  gO  document symbols
--   <C-s> signature help (insert mode)
--
-- Only the genuinely missing ones are added below.
vim.api.nvim_create_autocmd("LspAttach", {
  group = vim.api.nvim_create_augroup("lsp-attach", { clear = true }),
  callback = function(args)
    local client = vim.lsp.get_client_by_id(args.data.client_id)
    if not client then
      return
    end
    local buf = args.buf
    local function map(lhs, rhs, desc)
      vim.keymap.set("n", lhs, rhs, { buffer = buf, desc = desc })
    end

    -- Not a default: Vim's own `gd` is a local-declaration motion.
    map("gd", vim.lsp.buf.definition, "Go to definition")

    -- K is a default, but the default has no size limit and a long docstring
    -- takes over the screen. Skipped in Rust, where rustaceanvim binds K to
    -- its richer hover-with-actions.
    if client.name ~= "rust_analyzer" then
      map("K", function()
        vim.lsp.buf.hover({ border = vim.g.ui_border, max_width = 80, max_height = 16, wrap = true })
      end, "Hover")

      -- A window to READ in, rather than glance at: twice the size, and it
      -- survives cursor movement, which K does not.
      -- Press gK again to step inside and scroll, then q to close from there.
      -- Esc closes it without entering it (see keymaps.lua).
      map("gK", function()
        vim.lsp.buf.hover({
          border = vim.g.ui_border,
          max_width = 100,
          max_height = 30,
          wrap = true,
          close_events = { "BufLeave", "InsertEnter" },
        })
      end, "Read documentation")
    end

    if client:supports_method("textDocument/inlayHint") then
      vim.lsp.inlay_hint.enable(true, { bufnr = buf })
    end

    -- Folds that understand comments and regions, which treesitter does not.
    if client:supports_method("textDocument/foldingRange") then
      vim.wo[vim.api.nvim_get_current_win()][0].foldexpr = "v:lua.vim.lsp.foldexpr()"
    end

    -- ruff and the type checker share Python buffers: ruff lints and formats,
    -- the type checker does types and hover. Without this you get two hovers,
    -- and ruff's is almost always the useless one.
    if client.name == "ruff" then
      client.server_capabilities.hoverProvider = false
    end

    -- Semantic tokens paint over treesitter at a higher priority, and
    -- everforest predates the @lsp.type.* groups, so the two layers disagree
    -- and colours appear to shift. Delete this line to try them; :Inspect on
    -- any word shows which layer is painting it.
    client.server_capabilities.semanticTokensProvider = nil
  end,
})

--------------------------------------------------------------------------------
-- :DiagCycle and :DocsToggle
--------------------------------------------------------------------------------
-- Commands rather than keymaps, so this file owns the behaviour and
-- keymaps.lua owns the keys. Both are visible in :command.

-- Three display levels. Gutter signs stay on in all of them, so you never lose
-- track of which lines have problems.
--   float   nothing inline; a popup when the cursor rests on a problem
--   inline  message at the end of every affected line
--   off     gutter signs only
local levels = { "float", "inline", "off" }
local level = 1

-- Documentation popups on cursor hold. Off by default.
local docs = false

-- ONE CursorHold handler, not two. Diagnostics and documentation want the same
-- event and the same screen space, so a single handler picks between them:
-- a problem on this line wins, documentation fills the silence. Two competing
-- handlers would race and the winner would depend on registration order.
--
-- CursorHold fires after 'updatetime' of no input and then not again until you
-- move, which is exactly "the cursor has been sitting on this for a while".
-- vim.g.popup_idle_ms in options.lua sets that wait; nothing here opens on a
-- keystroke. In insert mode nothing opens at all: CursorHold is normal mode
-- only, and CursorHoldI is deliberately left unused.
local hold = vim.api.nvim_create_augroup("cursorhold-popup", { clear = true })

local function refresh()
  vim.api.nvim_clear_autocmds({ group = hold })

  vim.diagnostic.config({
    virtual_text = levels[level] == "inline" and { spacing = 2, prefix = "\u{25CF}" } or false,
    virtual_lines = false,
  })

  local want_diag = levels[level] == "float" and vim.diagnostic.is_enabled()
  if not want_diag and not docs then
    return
  end

  vim.api.nvim_create_autocmd("CursorHold", {
    group = hold,
    callback = function()
      -- Never stack popups. If a floating window is already open, do
      -- nothing; they close themselves on CursorMoved, so the next pause
      -- finds a clear screen. relative ~= "" is what makes a window floating.
      for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
        if vim.api.nvim_win_get_config(win).relative ~= "" then
          return
        end
      end

      if want_diag then
        local lnum = vim.api.nvim_win_get_cursor(0)[1] - 1
        if #vim.diagnostic.get(0, { lnum = lnum }) > 0 then
          -- scope "line", matching the set counted above. With "cursor" the
          -- two can disagree and open_float is handed an empty window.
          vim.diagnostic.open_float({ scope = "line", focus = false, header = "" })
          return
        end
      end

      if docs then
        -- focus = false matters: hover uses a fixed focus_id and focus
        -- defaults to true, so a second call lands the cursor INSIDE the
        -- window. On a repeating CursorHold that drags you out of the buffer.
        -- silent stops "No information available" firing on every bracket.
        vim.lsp.buf.hover({
          silent = true,
          focus = false,
          border = vim.g.ui_border,
          max_width = 80,
          max_height = 16,
          wrap = true,
        })
      end
    end,
  })
end

refresh() -- silent on startup

vim.api.nvim_create_user_command("DiagCycle", function()
  level = level % #levels + 1
  refresh()
  vim.notify("Diagnostics: " .. levels[level])
end, { desc = "Cycle diagnostic display: float / inline / off" })

vim.api.nvim_create_user_command("DiagToggle", function()
  local on = vim.diagnostic.is_enabled()
  vim.diagnostic.enable(not on)
  refresh() -- tear the handler down too, or popups outlive the signs
  vim.notify("Diagnostics " .. (on and "off" or "on"))
end, { desc = "Diagnostics on/off, gutter signs included" })

vim.api.nvim_create_user_command("DocsToggle", function()
  docs = not docs
  refresh()
  vim.notify("Auto documentation: " .. (docs and "on" or "off"))
end, { desc = "Documentation popup on cursor hold" })

vim.api.nvim_create_user_command("FormatToggle", function(a)
  if a.bang then
    vim.b.autoformat = vim.b.autoformat == false
  else
    vim.g.autoformat = vim.g.autoformat == false
  end
  vim.notify("Format on save toggled")
end, { bang = true, desc = "Format on save (! = this buffer only)" })
