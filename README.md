# dotfiles

Shell configuration for bash and zsh. Seven files do the work.

```
.profile                   PATH and exported variables. POSIX sh, read once per login.
.zprofile                  one line: run .profile under zsh
.zshenv                    one line: skip the global compinit
.zshrc                     interactive zsh: history, completion, plugins, keys
.bashrc                    interactive bash: the same things, smaller
.config/shell/common.sh    everything both shells share: aliases, functions, fzf pickers
.config/zsh/plugins/       zsh-only plugins (ffmpeg_compress)
install.sh                 set up a new machine
```

The split is the whole design. Anything that is not zsh-specific goes in
`common.sh` and both shells get it; anything about PATH goes in `.profile` and
scripts, cron and `ssh host cmd` get it too.

## New machine

```sh
git clone <this repo> ~/dotfiles
~/dotfiles/install.sh
```

It installs what the distro has, fills the gaps from upstream into
`~/.local/bin` without sudo, clones the four zsh plugins, generates
completions, and symlinks everything with `stow --no-folding`.

Run it again whenever: every step checks before it acts. It never writes to
`~/.bashrc` or `~/.zshrc` — the installers for fzf, starship and zoxide all
offer to, and all of them are told not to.

```
--no-packages   no package manager, no sudo at all
--no-clone      offline: skip downloads and clones
--no-stow       skip the symlinking
--shell         also make zsh the login shell
```

## Finding things

| | |
|---|---|
| `?` | cheat sheet of your own commands, grouped by category. `? git` narrows it |
| `??` | the same list in fzf; the choice lands on the command line |
| `Ctrl-X ?` | `??` from inside a half-typed line |
| `doctor` | what is missing on this machine and how to install it |
| `help` / `Alt-h` | documentation for the command you are typing, builtins included |

`?` lays itself out to the terminal: one column below 120 characters wide, two
above, and it pages only when the list would scroll off the screen. Widths are
measured in display columns rather than bytes, so UTF-8 accents and the colour
escapes do not throw the second column off; the name column is sized per
category, so one long name does not indent the whole sheet.

Both read the files as text. Two comment conventions drive them:

```sh
#== Files                                           <- starts a category
## bigfiles: the 20 largest files under the cwd     <- registers a command
alias bigfiles='...'
```

Write the comment, it shows up. There is no index to keep in sync, which is why
the old 190-line `cheat.sh` is gone. `~/.config/shell/local.sh` is scanned too
and is not in the repo — the place for work hostnames and anything else that
should stay on one machine.

## Keys

| | |
|---|---|
| `Ctrl-R` | history · `Ctrl-T` files · `Alt-C` cd |
| `Ctrl-G` then `f b t r h s l w` | git files, branches, tags, remotes, hashes, stashes, reflogs, worktrees (`Ctrl-G ?` lists them) |
| `Tab` | completion through fzf, with previews for `cd`, `kill` and `systemctl` |
| `Esc` `Esc` | put `sudo` in front of this line, or the last one |
| `Ctrl-←` `Ctrl-→` | move by word · `Ctrl-Backspace` delete a word |
| `↑` | history filtered by what you have already typed |

## fzf pickers

`fkill` processes · `gkill` GPU processes · `ts` tmux sessions · `fvenv`
virtualenvs · `fssh` ssh hosts · `fpkg` packages · `frg` ripgrep into `$EDITOR`
· `fman` man pages · `gsw` git branches · `gfix` a commit to fix up. All of
them are in `?`.

## Notes

**No plugin manager.** Five plugins do not need one. `_plug` in `.zshrc` uses
the distro package when there is one and clones when there is not. Hand-written
loading benchmarks level with antidote and ahead of zinit, and the real cost in
a zsh startup is forks from `eval "$(tool init)"` and an uncached `compinit`,
both of which are handled here.

**Order in `.zshrc` is load bearing.** completions on `fpath` → `compinit` →
fzf → fzf-tab → tools → prompt → `common.sh` → autosuggestions → syntax
highlighting last. Each step says why in a comment.

**Ubuntu.** `fd` is `fdfind` and `bat` is `batcat` there, and fzf previews run
in a non-interactive shell where aliases do not exist — so `install.sh`
symlinks the real names into `~/.local/bin`. It also installs a current fzf
when the distro one is older than 0.48, which is where `fzf --zsh` starts.

**Prompt.** oh-my-posh if its config is there, else starship, else a plain
git-aware prompt built in. Nothing to install for the fallback.

Measure a change: `hyperfine -N -w 3 -r 30 'zsh -i -c exit'`.
Find the slow line: `zmodload zsh/zprof` at the top of `.zshrc`, `zprof` at the
bottom.
