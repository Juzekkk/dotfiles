# Neovim config

Built-in plugin manager (`vim.pack`), native LSP client, Mason for installing
servers. Twenty plugins, eight Lua files, no distro.

Needs Neovim **0.12+**.

## Install

```bash
mv ~/.config/nvim ~/.config/nvim.bak          # keep what you have
mv ~/.local/share/nvim ~/.local/share/nvim.bak
mv ~/.local/state/nvim ~/.local/state/nvim.bak

cp -r ./nvim ~/.config/nvim
nvim                                          # plugins clone, Mason installs servers
```

Try it without committing first: `NVIM_APPNAME=nvim-new nvim`, with the config
in `~/.config/nvim-new`.

Expect noise on the very first start while treesitter parsers build and Mason
downloads servers. Then `:restart` and `:checkhealth`.

Roll back: `rm -rf ~/.config/nvim && mv ~/.config/nvim.bak ~/.config/nvim`.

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

| Tool | For | Install |
|---|---|---|
| `git` | vim.pack clones plugins | system |
| `fzf`, `ripgrep` | the finder | system |
| `tree-sitter` CLI | building parsers | `cargo install tree-sitter-cli` |
| `lazygit` | `<leader>gg` | system |
| `zoxide` | `<leader>fz` | system |
| Nerd Font | file icons | nerdfonts.com |

Language servers come from Mason (`:Mason`), with two exceptions:

- **rust-analyzer**: `rustup component add rust-analyzer`. rustaceanvim
  deliberately ignores Mason's copy, because it is built against a different
  toolchain than your project.
- **codelldb** for Rust debugging: `:MasonInstall codelldb`. That one Mason
  does provide, and rustaceanvim finds it.

Formatters, if you want format-on-save: `stylua`, `ruff`, `rustfmt`,
`clang-format`, `shfmt`, `jq`.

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
