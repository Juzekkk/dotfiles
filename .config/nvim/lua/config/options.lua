--------------------------------------------------------------------------------
-- options.lua
--------------------------------------------------------------------------------
-- DEFINES: vim options only. No keymaps, no autocmds, no plugin setup.
--------------------------------------------------------------------------------
local o = vim.o

-- nvim-tree replaces netrw; both fight over directory buffers if netrw loads.
-- Has to happen before netrw does, which is why it sits in the first file.
vim.g.loaded_netrw = 1
vim.g.loaded_netrwPlugin = 1

-- Behaviour
o.autowriteall = true
o.undofile = true
o.swapfile = false
o.confirm = true -- ask instead of "E37: No write since last change"
o.clipboard = "unnamedplus"
o.splitright = true
o.splitbelow = true
o.scrolloff = 10
o.updatetime = 250 -- also the delay before CursorHold popups appear
o.ignorecase = true
o.smartcase = true

-- Indentation. Per-language overrides live in after/ftplugin/.
o.tabstop = 4
o.shiftwidth = 4
o.expandtab = true
o.smartindent = true

-- Appearance
o.termguicolors = true
o.number = true
o.relativenumber = true
o.signcolumn = "yes"
o.showmode = false -- lualine shows it
o.showcmd = false
o.laststatus = 3 -- one statusline for all windows
o.breakindent = true
o.guicursor = "n-v-sm:block,i-t-ci-ve-c:ver25,r-cr-o:hor20"
vim.opt.fillchars = { eob = " ", fold = " " }

-- One setting for every floating window: hover, diagnostics, pickers, dap.
-- "solid" draws the border cells as spaces rather than box-drawing glyphs;
-- ui.lua then paints those cells in the window's own colour so the frame
-- reads as padding. Set it to "rounded" or "single" to get a visible frame
-- everywhere.
vim.g.ui_border = "solid"
o.winborder = vim.g.ui_border

-- Folds: treesitter by default, LSP where the server supports it (lsp.lua).
-- Everything open on load.
o.foldenable = true
o.foldlevel = 99
o.foldmethod = "expr"
o.foldexpr = "v:lua.vim.treesitter.foldexpr()"
o.foldtext = ""
o.foldcolumn = "0"

-- blink.cmp reads this
o.completeopt = "menu,menuone,noselect,popup,fuzzy"
