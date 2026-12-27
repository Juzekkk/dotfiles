--------------------------------------------------------------------------------
-- ui.lua
--------------------------------------------------------------------------------
-- DEFINES: colourscheme, border flattening, icons, treesitter, statusline,
--          cursor animation, markdown rendering.
-- No keymaps here. Keymaps are all in keymaps.lua.
--------------------------------------------------------------------------------

--------------------------------------------------------------------------------
-- Colourscheme
--------------------------------------------------------------------------------
vim.g.everforest_background = "hard" -- "soft" | "medium" | "hard"
vim.g.everforest_enable_italic = 1
vim.g.everforest_ui_contrast = "low"
vim.g.everforest_better_performance = 1
vim.cmd.colorscheme("everforest")

--------------------------------------------------------------------------------
-- Borderless floats
--------------------------------------------------------------------------------
-- vim.g.ui_border is "solid", so Neovim draws each border cell as a space
-- instead of a box-drawing character. That alone is not enough: the space is
-- still painted with the border highlight, so a frame in a different colour
-- remains. Linking each border group to its window group makes that ring take
-- the window's own background, which reads as padding.
--
-- This is why "rounded" never looked right: an arc glyph is drawn on a
-- rectangular background cell, so the corner stays square whatever the font.
--
-- Re-run on ColorScheme, because loading a theme clears every highlight.
local function flatten_borders()
  local links = {
    FloatBorder = "NormalFloat",
    BlinkCmpMenuBorder = "BlinkCmpMenu",
    BlinkCmpDocBorder = "BlinkCmpDoc",
    BlinkCmpSignatureHelpBorder = "BlinkCmpSignatureHelp",
    FzfLuaBorder = "FzfLuaNormal",
    FzfLuaPreviewBorder = "FzfLuaPreviewNormal",
  }
  for border, window in pairs(links) do
    vim.api.nvim_set_hl(0, border, { link = window })
  end
end

vim.api.nvim_create_autocmd("ColorScheme", {
  group = vim.api.nvim_create_augroup("flatten-borders", { clear = true }),
  callback = flatten_borders,
})
flatten_borders()

--------------------------------------------------------------------------------
-- Icons
--------------------------------------------------------------------------------
require("mini.icons").setup()
-- Registers mini.icons under the nvim-web-devicons API, so lualine, fzf-lua
-- and nvim-tree get icons from this one plugin instead of a second one.
MiniIcons.mock_nvim_web_devicons()

--------------------------------------------------------------------------------
-- Treesitter
--------------------------------------------------------------------------------
-- The "main" branch does one job: install and update parsers. Highlighting and
-- indentation are core Neovim features that we switch on ourselves below.
--
-- Neovim 0.12 bundles parsers for c, lua, markdown, query, vim and vimdoc
-- only, so python and rust genuinely need this plugin. Requires tree-sitter
-- (the CLI) on PATH.
--
-- A global, so that ~/dotfiles/install.sh can build the same list ahead of
-- the first start and wait for it. install() itself runs in the background.
vim.g.treesitter_parsers = {
  "bash", "c", "diff", "git_config", "gitcommit", "json", "lua", "luadoc",
  "markdown", "markdown_inline", "python", "query", "regex", "rust", "toml",
  "vim", "vimdoc", "yaml",
}
require("nvim-treesitter").install(vim.g.treesitter_parsers)

vim.api.nvim_create_autocmd("FileType", {
  group = vim.api.nvim_create_augroup("treesitter-start", { clear = true }),
  callback = function(ev)
    -- pcall because start() throws for a filetype with no installed parser
    if pcall(vim.treesitter.start) then
      vim.bo[ev.buf].indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
    end
  end,
})

--------------------------------------------------------------------------------
-- Statusline
--------------------------------------------------------------------------------
local function lsp_names()
  local names = {}
  for _, client in ipairs(vim.lsp.get_clients({ bufnr = 0 })) do
    table.insert(names, client.name)
  end
  return #names == 0 and "" or ("LSP: " .. table.concat(names, ", "))
end

local function venv()
  local v = vim.env.VIRTUAL_ENV or vim.env.CONDA_DEFAULT_ENV
  return v and ("venv: " .. vim.fn.fnamemodify(v, ":t")) or ""
end

local function macro_recording()
  local reg = vim.fn.reg_recording()
  return reg == "" and "" or ("recording @" .. reg)
end

require("lualine").setup({
  options = {
    globalstatus = true,
    component_separators = "",
    section_separators = "",
  },
  sections = {
    lualine_a = { "mode" },
    lualine_b = {},
    lualine_c = {
      { "filename", path = 1 },
      "branch",
      "diff",
      "diagnostics",
      macro_recording,
    },
    lualine_x = { venv, lsp_names, "filetype" },
    lualine_y = { "progress", "location" },
    lualine_z = {},
  },
})

--------------------------------------------------------------------------------
-- Markdown
--------------------------------------------------------------------------------
-- Wrapping is not left to the plugin: it would set 'wrap' itself on every
-- redraw and undo <leader>tw. after/ftplugin/markdown.lua turns wrap on;
-- <leader>tw turns it off, for wide tables. <leader>tm switches the rendered
-- view off and back on.
require("render-markdown").setup({})
