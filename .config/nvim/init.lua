--------------------------------------------------------------------------------
-- init.lua
--------------------------------------------------------------------------------
-- DEFINES: leader keys, plugin build hooks, the plugin list, the load order.
-- Everything else lives in lua/config/. Nothing is configured here.
--------------------------------------------------------------------------------

if vim.fn.has("nvim-0.12") == 0 then
  vim.notify("This config needs Neovim 0.12+ (vim.pack)", vim.log.levels.ERROR)
  return
end

-- Leader must be set before the first keymap is created, or <leader> is
-- recorded as the literal "\".
vim.g.mapleader = " "
vim.g.maplocalleader = " "

--------------------------------------------------------------------------------
-- Build hooks
--------------------------------------------------------------------------------
-- This block MUST come before the first vim.pack.add() below.
--
-- When nvim-pack-lock.json exists, every plugin in it is installed during that
-- first add() call. An autocmd registered after the call has not been created
-- yet when the install events fire, so the build step is silently skipped and
-- you are left with, for example, treesitter but no parsers.
--
-- The build command for each plugin is carried in its own spec, in the `data`
-- field, so this handler stays generic and the plugin list stays readable.
vim.api.nvim_create_autocmd("PackChanged", {
  group = vim.api.nvim_create_augroup("pack-build", { clear = true }),
  callback = function(ev)
    if ev.data.kind == "delete" then
      return
    end
    local build = ev.data.spec.data and ev.data.spec.data.build
    if not build then
      return
    end
    -- On install the hook runs BEFORE the plugin is loaded, so its commands
    -- do not exist yet.
    if not ev.data.active then
      pcall(vim.cmd.packadd, ev.data.spec.name)
    end
    vim.schedule(function()
      vim.cmd(build)
    end)
  end,
})

--------------------------------------------------------------------------------
-- Plugins
--------------------------------------------------------------------------------
-- One add() call, which is the shape vim.pack was designed around. Order in
-- this list is load order, so a plugin that another one needs goes above it.
--
-- There is no lazy loading. At this size it costs a few dozen milliseconds;
-- measure with `nvim --startuptime /tmp/s.log` before worrying about it.
--
--   :lua vim.pack.update()              update everything, shows a diff first
--   :lua vim.pack.update({ "fzf-lua" }) update one
--   :lua vim.pack.del({ "fzf-lua" })    delete (remove from this list first)
--   :lua =vim.pack.get()                what is installed
local function gh(repo, opts)
  return vim.tbl_extend("force", { src = "https://github.com/" .. repo }, opts or {})
end

vim.pack.add({
  -- Look
  gh("sainnhe/everforest"),
  gh("echasnovski/mini.icons"),
  gh("nvim-lualine/lualine.nvim"),

  -- Editing
  gh("nvim-treesitter/nvim-treesitter", {
    version = "main",
    data = { build = "TSUpdate" }, -- picked up by the hook above
  }),
  gh("ibhagwan/fzf-lua"),
  gh("nvim-tree/nvim-tree.lua"),
  gh("stevearc/conform.nvim"),
  gh("saghen/blink.cmp", { version = vim.version.range("1.*") }),
  gh("lewis6991/gitsigns.nvim"),
  gh("folke/which-key.nvim", { version = vim.version.range("3.*") }),
  gh("MeanderingProgrammer/render-markdown.nvim"),

  -- Language servers.
  -- nvim-lspconfig is here as a DATA package only. Its require() framework is
  -- deprecated in favour of vim.lsp.config, but the plugin still ships the
  -- cmd / filetypes / root_markers defaults for every server, which is why
  -- the files in after/lsp/ can be three lines long instead of twenty.
  gh("neovim/nvim-lspconfig"),
  gh("mason-org/mason.nvim"),
  gh("mason-org/mason-lspconfig.nvim"),
  gh("folke/lazydev.nvim"),
  gh("mrcjkb/rustaceanvim"),

  -- Debugging
  gh("mfussenegger/nvim-dap"),
  gh("igorlfs/nvim-dap-view", { version = vim.version.range("1.*") }),
  gh("mfussenegger/nvim-dap-python"),
})

--------------------------------------------------------------------------------
-- Load order
--------------------------------------------------------------------------------
require("config.options") -- vim options
require("config.ui") -- colourscheme, statusline, treesitter, icons
require("config.editor") -- pickers, file tree, completion, formatting, git
require("config.lsp") -- mason, servers, per-buffer LSP behaviour
require("config.debug") -- dap
require("config.keymaps") -- every global keymap, in one place
require("config.autocmds") -- everything else that reacts to an event
