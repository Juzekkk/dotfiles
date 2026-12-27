# dotfiles

zsh, Neovim, tmux, git and podman on Arch or Ubuntu: linked into place with
GNU stow, installed by one script.

```
.profile                   PATH and exported variables. POSIX sh, read once per login.
.zprofile                  one line: run .profile under zsh
.zshenv                    one line: Ubuntu's global compinit off, .zshrc caches its own
.zshrc                     interactive zsh: history, completion, plugins, keys
.bashrc                    interactive bash: the same things, smaller
.config/shell/common.sh    everything both shells share: aliases, functions, fzf pickers
.config/zsh/plugins/       zsh-only plugins (ffmpeg_compress)
.config/starship.toml      the prompt, for both shells
.config/nvim/              Neovim, with its own README
.config/tmux/tmux.conf     tmux
.config/git/               git settings every machine shares, and the global ignore
.config/containers/        podman
.config/kitty/ lazygit/ mpv/ k9s/
install.sh                 set up a machine, or check one
```

The split is the whole design. Anything that is not zsh-specific goes in
`common.sh` and both shells get it; anything about PATH goes in `.profile` and
scripts, cron and `ssh host cmd` get it too.

## New machine

```sh
git clone <this repo> ~/dotfiles
~/dotfiles/install.sh
```

It asks for sudo once, then for three things on the way: your name and email
for git, whether to create an SSH key, and whether to put that key on GitHub.
The rest runs on its own. A first run takes a few minutes, most of them
Neovim building parsers and Mason downloading language servers.

Run it again whenever you like. Every step checks before it acts, so a second
run only does what is new or missing.

| step | |
|---|---|
| `packages` | distro packages, from the table at the top of `install.sh` |
| `upstream` | what the distro lacks or ships too old, into `~/.local`, no sudo |
| `link` | moves whatever is in the way to `~/.dotfiles-backup/<date>`, then stows |
| `shell` | zinit and its plugins, completions, zsh as the login shell |
| `podman` | rootless containers: subordinate ids for your user |
| `git` | name and email, SSH key (also for signing), GitHub |
| `toolchains` | Rust through rustup, with rust-analyzer |
| `nvim` | plugins, treesitter parsers, language servers, formatters, debugger |

```
./install.sh                   all of it
./install.sh nvim git          only these steps
./install.sh --skip podman     all but these (comma-separated)
./install.sh --check           what is missing; changes nothing (also: doctor)
--yes                          ask nothing: no SSH key, no GitHub
--name NAME --email EMAIL      git identity, instead of asking
--gui / --no-gui               kitty, mpv, fonts, clipboard; default: when there is a display
```

At the end every step is listed as ok or FAILED. A failed step does not stop
the ones after it: fix it, then run that step alone.

## Adding things

**A tool** is a line in the `PACKAGES` table at the top of `install.sh`: the
command to look for, then the package name on Arch and on Ubuntu, `-` where
there is none.

```
# command        arch             ubuntu           group
hyperfine        hyperfine        hyperfine
```

When a distro does not have it, or has it too old, add a line to `UPSTREAM`
below that, with the minimum version and an `up_<name>` function that puts the
release in `~/.local/bin`. The ones there are four lines each; copy one.

**A config file** goes in the repo at the path it has under `~`; then
`./install.sh link`.

**A step** is a `step_<name>` function plus its name in `STEPS`. Each step runs
in its own subshell with `set -e`, so its first failing command ends that step
and nothing else.

**One machine only:** `~/.config/shell/local.sh` for the shell (sourced, read
by `?`, not in the repo), `~/.gitconfig` for git.

A program that saves its settings by replacing the file instead of writing
into it leaves a real file where the link was. `--check` reports that as not
linked. Copy the file into the repo before `./install.sh link`, which would
otherwise move it to the backup folder.

## Git

What every machine shares is in `.config/git/config`: nvim, delta, `main`,
signing with SSH keys. What belongs to you or to the machine is in
`~/.gitconfig`, which `./install.sh git` writes and the repo never sees:

- **name and email**, asked once (or `--name`, `--email`)
- **`~/.ssh/id_ed25519`**, one key for both pushing and signing, created only
  if you say yes, with a passphrase if you type one
- **`user.signingkey`**, set once the key exists. Signing itself stays off:
  `git commit -S` signs one commit, `git config commit.gpgsign true` inside a
  repo signs all of them there.
- **`~/.ssh/allowed_signers`** with your own key, so `git log --show-signature`
  checks your commits locally
- **GitHub**: gh logs in (or adds the two scopes it needs), switches to SSH,
  and uploads the key twice: once to push with, once as a signing key, which
  is what makes the commits you do sign show as Verified

## tmux

The prefix stays `C-b`. `C-Space` is completion in Neovim's insert mode here,
and `C-a` is kitty's prefix and the start of the line in zsh.

| after the prefix | |
|---|---|
| `\|` `-` | split side by side / one above the other, in the same folder |
| `h` `j` `k` `l` | move between panes |
| `H` `J` `K` `L` | resize, repeat while holding |
| `c` | new window, in the same folder |
| `[` | copy mode: `v` selects, `y` copies, to the system clipboard too |
| `d` | detach; `ta <name>`, or `ts` to pick one in fzf, to come back |
| `r` | reload the config |

Mouse on, windows count from 1, colours from the terminal's theme, no plugins.

## Podman

Rootless: no daemon, no group, no sudo. `./install.sh podman` makes sure your
user has subordinate ids in `/etc/subuid` and `/etc/subgid` (distros do not
always add them), and `.config/containers/registries.conf.d/docker-hub.conf`
makes short names like `podman run nginx` resolve on Docker Hub. Docker, if
you have it, is left alone: `docker` is still docker.

## Finding things

| | |
|---|---|
| `?` | cheat sheet of your own commands, grouped by category. `? git` narrows it |
| `??` | the same list in fzf; the choice lands on the command line |
| `Ctrl-X ?` | `??` from inside a half-typed line |
| `doctor` | what this machine is missing: `install.sh --check` |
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

**zinit.** Four plugins, zsh-completions, fzf-tab, zsh-autosuggestions and
zsh-syntax-highlighting, plus fzf-git.sh. All but zsh-completions load in
turbo mode, just after the prompt appears, so the prompt does not wait for
them. `zinit update --all` updates them; `zinit times` says what each costs.

**Order in `.zshrc` is load bearing.** completions on `fpath` → `compinit` →
fzf → fzf-tab → tools → prompt → `common.sh` → autosuggestions → syntax
highlighting last. Each step says why in a comment.

**Prompt.** starship, set up in `.config/starship.toml` to look like the old
oh-my-posh theme: the full path in blue, the branch in grey with `*` `+` `?`
marks, `⇡⇣` in cyan, `❯` red after a failure, the duration on the right once a
command takes 5 s. In zsh, Enter shrinks it to `❯ command`, so scrollback
reads as a list of commands. Without starship there is a plain git-aware
prompt.

**Ubuntu.** Its packages trail upstream, so a few come from the projects'
own releases, always into `~/.local`: Neovim (this config needs 0.12),
tree-sitter (0.26.1+), fzf when older than 0.48, starship and lazygit when
missing, and uv. gh comes from GitHub's apt repository, which keeps it
current. `fd` is `fdfind` and `bat` is `batcat` there, and fzf previews run in
a non-interactive shell where aliases do not exist, so `install.sh` links the
real names into `~/.local/bin`.

**Nothing writes into the repo by accident.** `~/.zshenv` and friends are
symlinks into this repo, so an installer that appends to them would edit the
repo: rustup and uv are both run with their leave-my-rc-alone flags. And
`git config --global` writes to `~/.config/git/config`, this repo, whenever
`~/.gitconfig` does not exist, so `install.sh` creates that file first.

Measure a change: `hyperfine -N -w 3 -r 30 'zsh -i -c exit'`.
Find the slow line: `zmodload zsh/zprof` at the top of `.zshrc`, `zprof` at the
bottom.
