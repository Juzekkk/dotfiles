--------------------------------------------------------------------------------
-- editor.lua
--------------------------------------------------------------------------------
-- DEFINES: fuzzy finder, file tree, completion, formatting, git signs,
--          which-key groups.
-- No keymaps here except the buffer-local ones a plugin hands us on attach.
--------------------------------------------------------------------------------

--------------------------------------------------------------------------------
-- fzf-lua — fuzzy finder
--------------------------------------------------------------------------------
-- Needs `fzf` and `rg` on PATH.
local fzf = require("fzf-lua")
fzf.setup({
  "default-title",
  winopts = {
    height = 0.85,
    width = 0.85,
    border = vim.g.ui_border,
    preview = { layout = "flex", horizontal = "right:50%", border = vim.g.ui_border },
  },
  keymap = {
    builtin = { ["<C-u>"] = "preview-page-up", ["<C-d>"] = "preview-page-down" },
    fzf = { ["ctrl-q"] = "select-all+accept" }, -- send results to quickfix
  },
  files = { hidden = true },
  grep = {
    hidden = true,
    -- Search ignored files too, but never inside .git/
    rg_opts = "--column --line-number --no-heading --color=always --smart-case "
      .. "--hidden --no-ignore --glob '!.git/*' --max-columns=4096 -e",
  },
})

-- Route vim.ui.select through fzf, so LSP code actions and friends look like
-- every other picker.
fzf.register_ui_select()

--------------------------------------------------------------------------------
-- nvim-tree — sidebar file explorer
--------------------------------------------------------------------------------
require("nvim-tree").setup({
  sync_root_with_cwd = true,
  respect_buf_cwd = true,
  update_focused_file = {
    enable = true, -- highlight the current file
    update_root = false, -- but never move the root behind your back
  },
  hijack_directories = { enable = true, auto_open = true },
  view = { width = 34, side = "left", preserve_window_proportions = true },
  renderer = { group_empty = true, indent_markers = { enable = true } },
  filters = { dotfiles = false, custom = { "^\\.git$", "__pycache__", "^\\.venv$" } },
  git = { enable = true, ignore = false },
  actions = { open_file = { window_picker = { enable = false } } },
})

--------------------------------------------------------------------------------
-- conform.nvim — formatting
--------------------------------------------------------------------------------
require("conform").setup({
  formatters_by_ft = {
    lua = { "stylua" },
    python = { "ruff_format", "ruff_organize_imports" },
    rust = { "rustfmt" },
    c = { "clang-format" },
    sh = { "shfmt" },
    json = { "jq" },
  },
  default_format_opts = { lsp_format = "fallback" },
  format_on_save = function(bufnr)
    -- Two switches: vim.g for everywhere, vim.b for this buffer only.
    if vim.g.autoformat == false or vim.b[bufnr].autoformat == false then
      return nil
    end
    return { timeout_ms = 1500, lsp_format = "fallback" }
  end,
})

--------------------------------------------------------------------------------
-- blink.cmp — completion
--------------------------------------------------------------------------------
-- One plugin instead of nvim-cmp plus five sources plus a snippet engine.
-- Pinned to the 1.* tag so it downloads a prebuilt fuzzy matcher and nothing
-- is compiled here.
--
-- NOTHING COVERS THE LINE WHILE YOU TYPE.
-- blink's own defaults are quiet; the three things that write over the line
-- you are editing were switched on here and are now off again:
--   ghost text    grey preview typed into the buffer at the cursor
--   signature     a window that opens as soon as you type an opening bracket
--   documentation a second pane beside the menu
-- The menu itself waits for vim.g.popup_idle_ms of stillness (options.lua).
-- On demand, none of it waiting on a timer:
--   <C-space>   menu, press again for documentation
--   <C-s>       signature help, insert mode -- a Neovim LSP default, not blink
--   <leader>ts  turn completion off altogether
local blink_opts = {
  -- Read by the <leader>ts toggle in keymaps.lua. blink ANDs this with its own
  -- default condition, so a per-buffer vim.b.completion = false still works.
  enabled = function()
    return vim.g.completion_enabled ~= false
  end,
  keymap = {
    preset = "enter", -- <CR> accepts, <C-e> dismisses, <C-n>/<C-p> move
    ["<Tab>"] = { "select_next", "snippet_forward", "fallback" },
    ["<S-Tab>"] = { "select_prev", "snippet_backward", "fallback" },
    ["<C-u>"] = { "scroll_documentation_up", "fallback" },
    ["<C-d>"] = { "scroll_documentation_down", "fallback" },
    ["<C-space>"] = { "show", "show_documentation", "hide_documentation" },
  },
  appearance = { nerd_font_variant = "mono" },
  completion = {
    -- Nothing preselected, so a stray <CR> inserts a newline and not an item.
    list = { selection = { preselect = false, auto_insert = true } },
    menu = {
      border = vim.g.ui_border,
      max_height = 12,
      auto_show_delay_ms = vim.g.popup_idle_ms,
    },
    documentation = {
      auto_show = false, -- <C-space> a second time
      window = { border = vim.g.ui_border, max_width = 70, max_height = 16 },
    },
    ghost_text = { enabled = false },
  },
  signature = {
    enabled = false, -- <C-s> in insert mode when you want it
    window = { border = vim.g.ui_border, max_width = 70, max_height = 8 },
  },
  sources = { default = { "lsp", "path", "snippets", "buffer" } },
  fuzzy = { implementation = "prefer_rust_with_warning" },
}

-- auto_show_delay_ms arrived in blink.cmp 1.7. blink validates its options and
-- aborts on a key it does not know, so an older revision pinned in
-- nvim-pack-lock.json would stop the whole config loading rather than ignore
-- one line. Validation runs before blink touches any state, so a second call
-- with the key removed starts from clean ground. Falling back to a manual menu
-- keeps the point of the change: nothing appears unless you ask for it.
if not pcall(require("blink.cmp").setup, blink_opts) then
  blink_opts.completion.menu.auto_show_delay_ms = nil
  blink_opts.completion.menu.auto_show = false
  require("blink.cmp").setup(blink_opts)
  vim.schedule(function()
    vim.notify(
      "blink.cmp is older than 1.7 and has no menu delay.\n"
        .. "The completion menu is manual for now: <C-space>.\n"
        .. "Run  :lua vim.pack.update()  to get the delay.",
      vim.log.levels.WARN
    )
  end)
end

--------------------------------------------------------------------------------
-- gitsigns
--------------------------------------------------------------------------------
require("gitsigns").setup({
  current_line_blame = false, -- toggled by <leader>tb
  current_line_blame_opts = { delay = 300, virt_text_pos = "eol" },
  on_attach = function(bufnr)
    -- Buffer-local, so they only exist in a file that is actually in a repo.
    -- This is the one place outside keymaps.lua that defines keys; gitsigns
    -- has no other way to scope them.
    local gs = require("gitsigns")
    local function map(mode, lhs, rhs, desc)
      vim.keymap.set(mode, lhs, rhs, { buffer = bufnr, desc = desc })
    end
    map("n", "]h", function() gs.nav_hunk("next") end, "Next hunk")
    map("n", "[h", function() gs.nav_hunk("prev") end, "Previous hunk")
    map("n", "<leader>hs", gs.stage_hunk, "Stage hunk")
    map("n", "<leader>hr", gs.reset_hunk, "Reset hunk")
    map("v", "<leader>hs", function() gs.stage_hunk({ vim.fn.line("."), vim.fn.line("v") }) end, "Stage selection")
    map("v", "<leader>hr", function() gs.reset_hunk({ vim.fn.line("."), vim.fn.line("v") }) end, "Reset selection")
    map("n", "<leader>hS", gs.stage_buffer, "Stage buffer")
    map("n", "<leader>hp", gs.preview_hunk, "Preview hunk")
    map("n", "<leader>hd", gs.diffthis, "Diff file")
    map("n", "<leader>hb", function() gs.blame_line({ full = true }) end, "Blame line")
  end,
})

--------------------------------------------------------------------------------
-- which-key
--------------------------------------------------------------------------------
-- It reads the `desc` of every keymap by itself, so the only thing to declare
-- here is what each <leader> prefix is called. That is the whole reason every
-- map in keymaps.lua carries a desc.
local wk = require("which-key")
wk.setup({ preset = "helix", notify = false })
wk.add({
  { "<leader>c", group = "Code" },
  { "<leader>d", group = "Debug" },
  { "<leader>f", group = "Find" },
  { "<leader>g", group = "Git" },
  { "<leader>h", group = "Hunks" },
  { "<leader>r", group = "Rust" },
  { "<leader>t", group = "Toggle" },
  { "<leader>x", group = "Diagnostics" },
})
