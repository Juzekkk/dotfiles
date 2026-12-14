#!/usr/bin/env bash
# ~/dotfiles/install.sh -- set up these dotfiles on a new machine.
#
#   git clone <repo> ~/dotfiles && ~/dotfiles/install.sh
#
# Safe to run again at any time: every step checks before it acts, so a second
# run installs only what is new. It never edits ~/.bashrc or ~/.zshrc -- the
# upstream installers for fzf, starship and zoxide all want to, and all of them
# are told not to. The rc files come from this repo and nothing else writes
# to them.
#
#   --no-packages   skip the distro package manager (no sudo is used at all)
#   --no-clone      skip git clones and downloads (offline)
#   --no-stow       skip the symlinking step
#   --shell         also make zsh the login shell (asks for your password)
#   -h, --help      this text

set -euo pipefail

DOTFILES="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BIN="$HOME/.local/bin"
DATA="${XDG_DATA_HOME:-$HOME/.local/share}"
ZPLUG="$DATA/zsh/plugins"

do_packages=1 do_clone=1 do_stow=1 do_shell=0
for arg in "$@"; do
    case "$arg" in
        --no-packages) do_packages=0 ;;
        --no-clone)    do_clone=0 ;;
        --no-stow)     do_stow=0 ;;
        --shell)       do_shell=1 ;;
        # Print the comment block at the top of this file and stop at the first
        # line that is not a comment, so the two never drift apart.
        -h|--help)     awk 'NR>1 && /^#/ { sub(/^# ?/, ""); print; next } NR>1 { exit }' \
                           "${BASH_SOURCE[0]}"; exit 0 ;;
        *)             echo "unknown option: $arg (try --help)" >&2; exit 2 ;;
    esac
done

say()  { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m warn\033[0m %s\n' "$*" >&2; }
has()  { command -v "$1" >/dev/null 2>&1; }

mkdir -p "$BIN" "$DATA/zsh/site-functions" "$ZPLUG" \
         "${XDG_STATE_HOME:-$HOME/.local/state}/zsh" \
         "${XDG_STATE_HOME:-$HOME/.local/state}/bash" \
         "${XDG_CACHE_HOME:-$HOME/.cache}/zsh"

#------------------------------------------------------------------------------
# 1. Distro packages
#------------------------------------------------------------------------------
# Only what the distro actually carries. Anything missing or too old is handled
# in step 2 from upstream, into ~/.local/bin, without sudo.
PKGS_COMMON="git stow zsh tmux fzf ripgrep bat jq curl unzip"

if [ "$do_packages" = 1 ]; then
    if has pacman; then
        say "pacman"
        # shellcheck disable=SC2086  # word splitting is the point here
        sudo pacman -S --needed --noconfirm $PKGS_COMMON fd eza zoxide git-delta \
            starship zsh-autosuggestions zsh-syntax-highlighting zsh-completions \
            bash-completion man-db tealdeer || warn "some pacman packages failed"
    elif has apt-get; then
        say "apt"
        sudo apt-get update -qq || true
        # eza, zoxide and delta are missing or ancient before Ubuntu 24.04;
        # `|| true` keeps the run going and step 2 fills the gaps.
        # shellcheck disable=SC2086
        sudo apt-get install -y $PKGS_COMMON fd-find eza zoxide git-delta \
            bash-completion man-db tldr || warn "some apt packages failed"
    elif has dnf; then
        say "dnf"
        # shellcheck disable=SC2086
        sudo dnf install -y $PKGS_COMMON fd-find eza zoxide git-delta \
            bash-completion man-db || warn "some dnf packages failed"
    else
        warn "no known package manager; install the tools yourself, then rerun"
    fi
else
    say "skipping packages"
fi

#------------------------------------------------------------------------------
# 2. The Debian/Ubuntu renames
#------------------------------------------------------------------------------
# Debian ships fd as fdfind and bat as batcat, because the names were taken.
# Every preview command in these dotfiles calls `fd` and `bat`, and an alias
# does not help: fzf previews run in a non-interactive shell where aliases do
# not exist. A symlink on PATH is the only fix that works everywhere.
link_rename() {
    local real="$1" want="$2"
    if ! has "$want" && has "$real"; then
        ln -sf "$(command -v "$real")" "$BIN/$want"
        say "linked $want -> $real"
    fi
}
link_rename fdfind fd
link_rename batcat bat

#------------------------------------------------------------------------------
# 3. Tools from upstream, no sudo, into ~/.local/bin
#------------------------------------------------------------------------------
# PATH may not contain ~/.local/bin yet in this shell, so look there by hand.
has_local() { has "$1" || [ -x "$BIN/$1" ]; }

if [ "$do_clone" = 1 ]; then
    # fzf. Shell integration (`fzf --zsh`) arrived in 0.48 and Ubuntu 24.04
    # still ships 0.44.1, where the flag is a hard error. Without a current
    # fzf the config silently drops back to the old key-binding scripts.
    if ! fzf --zsh </dev/null >/dev/null 2>&1 && ! "$BIN/fzf" --zsh </dev/null >/dev/null 2>&1; then
        say "fzf is missing or older than 0.48; installing a current one"
        if [ -d "$DATA/fzf/.git" ]; then
            git -C "$DATA/fzf" pull -q --ff-only || warn "fzf pull failed"
        else
            git clone -q --depth 1 https://github.com/junegunn/fzf "$DATA/fzf"
        fi
        # --bin downloads only the binary: no rc edits, no key-binding install.
        "$DATA/fzf/install" --bin >/dev/null
        ln -sf "$DATA/fzf/bin/fzf" "$BIN/fzf"
    fi

    # starship, if there is no prompt at all. oh-my-posh counts as one.
    if ! has_local starship && ! has_local oh-my-posh; then
        say "starship"
        curl -fsSL https://starship.rs/install.sh |
            sh -s -- --yes --bin-dir "$BIN" >/dev/null || warn "starship install failed"
    fi

    # zoxide, where the distro has none (Ubuntu < 24.04, Debian stable).
    if ! has_local zoxide; then
        say "zoxide"
        curl -fsSL https://raw.githubusercontent.com/ajeetdsouza/zoxide/main/install.sh |
            sh -s -- --bin-dir "$BIN" >/dev/null || warn "zoxide install failed"
    fi

    #--------------------------------------------------------------------------
    # 4. zsh plugins and fzf-git
    #--------------------------------------------------------------------------
    # .zshrc clones these on first run anyway; doing it here means the first
    # shell after install opens instantly instead of waiting on the network.
    # Anything the distro packaged is skipped: _plug prefers /usr/share.
    clone() {
        local url="$1" dir="$2" name
        name="$(basename "$dir")"
        for sys in "/usr/share/zsh/plugins/$name" "/usr/share/$name"; do
            [ -d "$sys" ] && { say "$name: using the distro package"; return 0; }
        done
        if [ -d "$dir/.git" ]; then
            git -C "$dir" pull -q --ff-only || warn "$name pull failed"
        else
            say "$name"
            git clone -q --depth 1 "$url" "$dir" || warn "$name clone failed"
        fi
    }
    clone https://github.com/Aloxaf/fzf-tab                    "$ZPLUG/fzf-tab"
    clone https://github.com/zsh-users/zsh-autosuggestions     "$ZPLUG/zsh-autosuggestions"
    clone https://github.com/zsh-users/zsh-syntax-highlighting "$ZPLUG/zsh-syntax-highlighting"
    clone https://github.com/zsh-users/zsh-completions         "$ZPLUG/zsh-completions"
    clone https://github.com/junegunn/fzf-git.sh               "$DATA/fzf-git.sh"
else
    say "skipping clones"
fi

#------------------------------------------------------------------------------
# 5. Completions
#------------------------------------------------------------------------------
# Written as files on fpath rather than `eval`-ed at every startup. Each eval
# in an rc file is a fork on every single shell; a file costs nothing.
say "completions"
gen() {
    local out="$DATA/zsh/site-functions/_$1"
    shift
    [ -s "$out" ] && return 0
    "$@" >"$out" 2>/dev/null || rm -f "$out"
}
has fnm    && gen fnm    fnm completions --shell zsh
has uv     && gen uv     uv generate-shell-completion zsh
has uvx    && gen uvx    uvx --generate-shell-completion zsh
has rustup && gen rustup rustup completions zsh
has gh     && gen gh     gh completion -s zsh
true   # keep the exit status clean: the last `has` above may well be false

#------------------------------------------------------------------------------
# 6. git
#------------------------------------------------------------------------------
# A git-aware prompt runs `git status` before every single prompt. In a large
# repository that is the slowest thing in the shell, and the untracked cache
# is what makes it bearable. Both settings are safe and local to this machine.
if has git; then
    say "git"
    git config --global core.untrackedCache true
    git config --global core.fsmonitor true
    has delta && git config --global core.pager delta
fi

#------------------------------------------------------------------------------
# 7. Symlink the dotfiles
#------------------------------------------------------------------------------
# --no-folding makes stow link individual files instead of linking a whole
# directory. Without it, ~/.config/nvim becomes one symlink into the repo and
# the first program that writes a new file in there puts it inside your repo.
if [ "$do_stow" = 1 ]; then
    if has stow; then
        say "stow"
        cd "$DOTFILES"
        if ! stow --no-folding --target="$HOME" --restow . ; then
            warn "stow reported conflicts above."
            warn "Those are real files in \$HOME that would be overwritten."
            warn "Move or delete them, then rerun:  stow --no-folding -R -t ~ ."
            exit 1
        fi
    else
        warn "stow is not installed; nothing was linked"
    fi
else
    say "skipping stow"
fi

#------------------------------------------------------------------------------
# 8. Login shell
#------------------------------------------------------------------------------
if [ "$do_shell" = 1 ]; then
    zsh_path="$(command -v zsh || true)"
    if [ -n "$zsh_path" ] && [ "${SHELL:-}" != "$zsh_path" ]; then
        grep -qxF "$zsh_path" /etc/shells 2>/dev/null ||
            echo "$zsh_path" | sudo tee -a /etc/shells >/dev/null
        say "making zsh your login shell"
        chsh -s "$zsh_path" || warn "chsh failed; run it yourself"
    fi
fi

#------------------------------------------------------------------------------
# Done
#------------------------------------------------------------------------------
say "done. Open a new shell, then:"
echo "    ?         your own commands, in fzf"
echo "    doctor    what is still missing and how to install it"
echo "    Ctrl-R    history     Ctrl-T  files     Alt-C  cd"
echo "    Ctrl-G f  git files   Ctrl-G b  branches  (Ctrl-G ? for the rest)"
