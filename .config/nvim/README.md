# Neovim config

Built-in plugin manager (`vim.pack`), native LSP client, Mason for installing
servers. Twenty plugins, eight Lua files, no distro.

Needs Neovim **0.12+**.

## Install

Part of the dotfiles: `~/dotfiles/install.sh` links this folder into
`~/.config/nvim` and installs everything under External tools below. To redo
just the Neovim part (plugins, parsers, servers, formatters) and wait for it:

```bash
~/dotfiles/install.sh nvim        # the log is ~/.local/state/dotfiles/nvim.log
```

Without the installer Neovim does the same on its first start, in the
background: expect noise while treesitter parsers build and Mason downloads
servers. Then `:restart` and `:checkhealth`.

Try it next to your own config first: copy this folder to
`~/.config/nvim-new` and run `NVIM_APPNAME=nvim-new nvim`.

`nvim-pack-lock.json` is in the repo, so every machine gets the same plugin
versions. `:lua vim.pack.update()` moves them forward; commit the lockfile
afterwards. Taking a plugin out of `init.lua` leaves it on disk and in the
lockfile until `:lua vim.pack.del({ "name.nvim" })`.

## Then press `<leader>?`

That opens `doc/myconfig.txt`, a real Vim help page with every key, where each
thing is defined, and what to do when something breaks. It is the actual
documentation; this README only covers installing.

Three more ways to find things without remembering any of it:

| | |
|---|---|
| `<leader>` then wait | which-key lists what can follow |
| `<leader>fk` | fuzzy-search every keymap by description |
| `:verbose nmap <key>` | which file and line defined this key |

## External tools

`install.sh` installs all of these; the table says where each one comes from.

| Tool | For | From |
|---|---|---|
| `git` | vim.pack clones plugins | distro |
| `fzf`, `ripgrep`, `fd` | the finder | distro; fzf upstream when older than 0.48 |
| `tree-sitter` CLI 0.26.1+, a C compiler | building parsers | distro on Arch, upstream on Ubuntu |
| `lazygit` | `<leader>gg` | distro, or upstream |
| `zoxide` | `<leader>fz` | distro |
| `wl-copy` or `xclip` | `clipboard=unnamedplus` | distro |
| Nerd Font symbols | file icons | built into kitty 0.36+; otherwise nerdfonts.com |

Language servers, formatters and the Rust debugger come from Mason.
`install.sh nvim` reads what to install from the config itself: the servers in
`ensure_installed` (`lua/config/lsp.lua`), every formatter in conform's list
that is not on PATH yet, and codelldb. Two come from elsewhere:

- **rust-analyzer** and **rustfmt**: from rustup (`install.sh toolchains`).
  rustaceanvim deliberately ignores Mason's rust-analyzer, because it is built
  against a different toolchain than your project.
- **jq**: a distro package.

## Layout

Every file states at the top what it defines. Nothing is defined twice.

```
init.lua                 leader, build hooks, the plugin list, load order
lua/config/options.lua   vim options
lua/config/ui.lua        colours, icons, treesitter, statusline, cursor
lua/config/editor.lua    finder, file tree, completion, format, git
lua/config/lsp.lua       mason, servers, LspAttach, the toggle commands
lua/config/debug.lua     dap
lua/config/keymaps.lua   every global key, no logic
lua/config/autocmds.lua  editor-wide event handlers
after/lsp/<server>.lua   per-server overrides, three to ten lines each
after/ftplugin/<ft>.lua  per-language options and buffer-local keys
doc/myconfig.txt         <leader>?
```

Two rules hold that shape:

**A key that does something complicated calls a command.** `<leader>td` is one
line in `keymaps.lua`; `:DiagCycle` lives in `lsp.lua`, next to the diagnostic
settings it changes. So `keymaps.lua` is a list you can read in one pass.

**Buffer-local keys live with whatever scopes them.** LSP keys in the
`LspAttach` autocmd, git keys in gitsigns' `on_attach`, language keys in
`after/ftplugin/`.

## Two things that look like style but are not

**Build hooks sit above the plugin list in `init.lua`.** When
`nvim-pack-lock.json` exists, every plugin in it is installed during the first
`vim.pack.add()` call. A `PackChanged` autocmd registered after that call does
not exist yet when the install events fire, so the build step is skipped
without a word and you get treesitter with no parsers.

**Server overrides live in `after/lsp/`, not `lsp/`.** nvim-lspconfig is
installed here as a data package, and it ships its own `lsp/<server>.lua` for
every server. Both directories are on the runtimepath, so `after/` is what
guarantees your file wins. In exchange, those files only carry what you are
changing: `cmd`, `filetypes` and `root_markers` already come from lspconfig.

## Day to day

```vim
:lua vim.pack.update()    " update plugins, shows a diff to confirm
:Mason                    " install or remove a language server
:lsp                      " what is attached to this buffer
:checkhealth              " why it is not
```

`nvim-pack-lock.json` pins plugin versions. It is generated; commit it, never
edit it. On another machine: pull, `:restart`, then
`:lua vim.pack.update(nil, { target = "lockfile" })`.

## Adding a language

1. Add the lspconfig server name to `ensure_installed` in `lua/config/lsp.lua`.
2. Restart. Mason installs it and starts it.
3. Only if you need to change something, add `after/lsp/<name>.lua` returning
   a table.

The file name must be the **lspconfig** name (`lua_ls`), not the Mason package
name (`lua-language-server`).
