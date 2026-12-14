--------------------------------------------------------------------------------
-- autocmds.lua
--------------------------------------------------------------------------------
-- DEFINES: editor-wide reactions to events. Plugin-specific and LSP autocmds
-- live with their plugin, in ui.lua / editor.lua / lsp.lua.
--------------------------------------------------------------------------------
local function group(name)
  return vim.api.nvim_create_augroup("cfg-" .. name, { clear = true })
end

-- `nvim some/folder` should actually work in that folder.
-- Neovim opens a buffer for the directory but leaves the working directory
-- where you launched from, which quietly breaks grep, the picker and LSP root
-- detection. nvim-tree has sync_root_with_cwd, so the :cd below re-roots it.
vim.api.nvim_create_autocmd("VimEnter", {
  group = group("dir-arg"),
  callback = function()
    if vim.fn.argc() ~= 1 then
      return
    end
    local arg = vim.fn.argv(0)
    if type(arg) ~= "string" or vim.fn.isdirectory(arg) == 0 then
      return
    end
    local dir = vim.fn.fnamemodify(arg, ":p")
    vim.cmd.cd(dir)
    -- Drop the placeholder directory buffer Neovim made for the argument
    local buf = vim.api.nvim_get_current_buf()
    if vim.fn.isdirectory(vim.api.nvim_buf_get_name(buf)) == 1 then
      vim.api.nvim_buf_delete(buf, { force = true })
    end
    require("nvim-tree.api").tree.open({ path = dir })
  end,
})

-- Flash what you just yanked
vim.api.nvim_create_autocmd("TextYankPost", {
  group = group("yank"),
  callback = function()
    vim.hl.on_yank({ higroup = "IncSearch", timeout = 200 })
  end,
})

-- Reopen a file where you left it
vim.api.nvim_create_autocmd("BufReadPost", {
  group = group("last-position"),
  callback = function(ev)
    if vim.bo[ev.buf].filetype == "gitcommit" then
      return
    end
    local mark = vim.api.nvim_buf_get_mark(ev.buf, '"')
    if mark[1] > 0 and mark[1] <= vim.api.nvim_buf_line_count(ev.buf) then
      pcall(vim.api.nvim_win_set_cursor, 0, mark)
    end
  end,
})

-- Equalise splits after the terminal is resized
vim.api.nvim_create_autocmd("VimResized", {
  group = group("resize"),
  callback = function()
    local tab = vim.api.nvim_get_current_tabpage()
    vim.cmd("tabdo wincmd =")
    vim.api.nvim_set_current_tabpage(tab)
  end,
})

-- Do not continue comments on Enter or with `o`.
-- Must be a FileType autocmd: every ftplugin resets formatoptions.
vim.api.nvim_create_autocmd("FileType", {
  group = group("formatoptions"),
  callback = function()
    vim.opt_local.formatoptions:remove({ "r", "o" })
  end,
})

-- Create missing parent directories when writing a new file
vim.api.nvim_create_autocmd("BufWritePre", {
  group = group("mkdir"),
  callback = function(ev)
    if ev.match:match("^%w%w+://") then
      return
    end
    vim.fn.mkdir(vim.fn.fnamemodify(vim.uv.fs_realpath(ev.match) or ev.match, ":p:h"), "p")
  end,
})
