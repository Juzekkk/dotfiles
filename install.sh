#!/usr/bin/env bash
# shellcheck disable=SC2329 # steps and installers are called by name
# ~/dotfiles/install.sh -- from a fresh Arch or Ubuntu to this whole setup.
#
#   git clone <this repo> ~/dotfiles && ~/dotfiles/install.sh
#
# Safe to run again at any time: every step checks before it acts, so a second
# run only does what is new. The steps, in the order they run:
#
#   packages    distro packages from the table below (sudo)
#   upstream    what the distro lacks or ships too old, into ~/.local
#   link        moves whatever is in the way to ~/.dotfiles-backup, then stows
#   shell       zinit and its plugins, completions, zsh as the login shell
#   podman      rootless containers: subordinate ids for your user
#   git         name and email, SSH key, commit signing, GitHub login and keys
#   toolchains  Rust (rustup, rust-analyzer)
#   nvim        plugins, parsers, language servers, formatters, debuggers
#
#   ./install.sh                  all of them
#   ./install.sh nvim git         only these
#   ./install.sh --skip podman    all but these (comma-separated)
#   ./install.sh --check          what is missing; changes nothing (= doctor)
#
# Options
#   --yes            ask nothing: no SSH key, no GitHub login (both need you)
#   --name NAME      git user.name, instead of asking
#   --email EMAIL    git user.email, instead of asking
#   --gui, --no-gui  the desktop packages (kitty, mpv, fonts, clipboard);
#                    by default only when there is a display
#   -h, --help       this text
#
# Nothing here writes into this repo through a symlink. The upstream
# installers that like to edit ~/.zshrc are all told not to, and your name,
# email and keys go to ~/.gitconfig and ~/.ssh, which are not in the repo.

set -uo pipefail

DOTFILES=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
BIN=$HOME/.local/bin
OPT=$HOME/.local/opt
DATA=${XDG_DATA_HOME:-$HOME/.local/share}
STATE=${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles
USER=${USER:-$(id -un)}

# What this script puts in ~ has to win over the distro's copy from here on,
# or the nvim step would run Ubuntu's nvim 0.11 instead of the current one.
export PATH="$BIN:$HOME/.cargo/bin:$PATH"

#==============================================================================
# Packages
#==============================================================================
# One tool per line: adding a tool is adding a line.
#
#   command  what to look for on PATH. A tool that is already there is left
#            alone, however it got there; `--check` lists those that are not.
#            - when the package has no command of its own.
#   arch     its name in the Arch repos, - for none
#   ubuntu   its name in the Ubuntu repos, - for none
#   group    gui: only with --gui, or when there is a display
#
# A - is not a gap: the Upstream table below covers whatever a distro does not
# carry, or carries too old.
PACKAGES=$(cat <<'EOF'
# command        arch             ubuntu           group
git              git              git
stow             stow             stow
zsh              zsh              zsh
tmux             tmux             tmux
curl             curl             curl
-                -                ca-certificates
unzip            unzip            unzip
cc               base-devel       build-essential           # treesitter compiles its parsers
python3          python           python3
-                -                python3-venv              # Mason puts basedpyright and ruff in venvs
ssh-keygen       openssh          openssh-client
man              man-db           man-db
-                bash-completion  bash-completion
fzf              fzf              fzf
rg               ripgrep          ripgrep
fd               fd               fd-find                   # Ubuntu calls it fdfind, linked below
bat              bat              bat                       # and this one batcat
eza              eza              eza
zoxide           zoxide           zoxide
delta            git-delta        git-delta
jq               jq               jq
tldr             tealdeer         tealdeer
starship         starship         starship
lazygit          lazygit          lazygit
gh               github-cli       -                         # too old in Ubuntu: GitHub's own repo
nvim             neovim           -                         # too old in Ubuntu: upstream
tree-sitter      tree-sitter-cli  -                         # too old in Ubuntu: upstream
rustup           rustup           rustup
uv               uv               -
podman           podman           podman
podman-compose   podman-compose   podman-compose
kitty            kitty            kitty            gui
mpv              mpv              mpv              gui
wl-copy          wl-clipboard     wl-clipboard     gui      # clipboard=unnamedplus in Neovim
xclip            xclip            xclip            gui
-                ttf-hack         fonts-hack       gui      # kitty.conf asks for Hack
EOF
)

#==============================================================================
# Upstream
#==============================================================================
# The fallback for the table above. When a command is missing after the
# packages step, or older than `minimum`, its installer runs. Each installer
# is a function further down, and everything but gh lands in ~/.local.
UPSTREAM=$(cat <<'EOF'
# command        minimum   installer
nvim             0.12      up_nvim          # vim.pack
tree-sitter      0.26.1    up_tree_sitter   # nvim-treesitter (main branch)
fzf              0.48      up_fzf           # fzf --zsh
starship         -         up_starship
lazygit          -         up_lazygit
gh               -         up_gh
uv               -         up_uv
rustup           -         up_rustup
EOF
)

STEPS=(packages upstream link shell podman git toolchains nvim)

#==============================================================================
# Helpers
#==============================================================================
say()  { printf '    %s\n' "$*"; }
warn() { printf '    \033[1;33m!\033[0m %s\n' "$*" >&2; }
has()  { command -v "$1" >/dev/null 2>&1; }

# A table without its comments and blank lines.
rows() { printf '%s\n' "$1" | sed 's/#.*//' | awk 'NF'; }

# The first version number in `<cmd> --version`; at_least <have> <need>.
version_of() { "$1" --version 2>/dev/null | sed -n '1s/^[^0-9]*\([0-9][0-9.]*[0-9]\).*/\1/p' || true; }
at_least() { [ -n "$1" ] && [ "$(printf '%s\n%s\n' "$2" "$1" | sort -V | head -n 1)" = "$2" ]; }

# Not root: through sudo. Root: as is, so a bare server needs no sudo.
sudo() { if [ "$(id -u)" = 0 ]; then "$@"; else command sudo "$@"; fi; }

# Run a command with its output hidden, and shown only if it fails.
quietly() {
    local log rc
    log=$(mktemp)
    "$@" >"$log" 2>&1 && rc=0 || rc=$?
    [ "$rc" = 0 ] || tail -n 25 "$log" | sed 's/^/      /' >&2
    rm -f "$log"
    return "$rc"
}

# Questions read the terminal, not stdin, so they work under `curl | bash`.
# With --yes, or without a terminal, ask gives the default and confirm says no.
tty_ok() { [ "$ASSUME_YES" = 0 ] && { : </dev/tty; } 2>/dev/null; }
ask() {
    local reply=""
    tty_ok && { read -r -p "    $1${2:+ [$2]}: " reply </dev/tty || true; }
    printf '%s' "${reply:-${2:-}}"
}
confirm() {
    local reply
    tty_ok || return 1
    read -r -p "    $1 [Y/n] " reply </dev/tty || return 1
    case $reply in [nN]*) return 1 ;; *) return 0 ;; esac
}

fetch() { curl -fsSL --retry 3 --connect-timeout 20 "$@"; }
# The newest release tag, read off the redirect: no API call, no rate limit.
latest_tag() { fetch -I -o /dev/null -w '%{url_effective}' "https://github.com/$1/releases/latest" | sed 's#.*/##'; }
# Each project spells the CPU its own way: arch_of <x86_64 name> <arm64 name>.
arch_of() {
    case $(uname -m) in
        x86_64 | amd64) echo "$1" ;;
        aarch64 | arm64) echo "$2" ;;
        *) warn "no upstream build for $(uname -m)"; return 1 ;;
    esac
}

# completion <name> <command...>: save a tool's own zsh completion on fpath,
# where compinit finds it, instead of `eval`-ing it in every shell. Rewritten
# only when the tool is newer than the file.
completion() {
    local out=$DATA/zsh/site-functions/_$1 bin
    shift
    bin=$(command -v "$1") || return 0
    [ -s "$out" ] && [ "$out" -nt "$(readlink -f "$bin")" ] && return 0
    mkdir -p "${out%/*}"
    if "$@" >"$out.new" 2>/dev/null && [ -s "$out.new" ]; then mv "$out.new" "$out"; else rm -f "$out.new"; fi
}

# Every path, relative to ~, that stow links: a dry run into an empty folder.
stow_targets() {
    local tmp
    tmp=$(mktemp -d)
    (cd "$DOTFILES" && stow -n -v --no-folding -t "$tmp" . 2>&1) | sed -n 's/^LINK: \(.*\) => .*/\1/p'
    rmdir "$tmp"
}

# Is ~/<path> already this repo's file, by its own symlink or a folded folder?
ours() {
    local real
    real=$(readlink -f "$HOME/$1" 2>/dev/null) || return 1
    case $real in "$DOTFILES"/*) return 0 ;; *) return 1 ;; esac
}

DISTRO=unknown
case $(. /etc/os-release 2>/dev/null; echo " ${ID:-} ${ID_LIKE:-} ") in
    *" arch "*) DISTRO=arch ;;
    *" ubuntu "* | *" debian "*) DISTRO=ubuntu ;;
esac

available() {
    case $DISTRO in
        arch) pacman -Si "$1" >/dev/null 2>&1 ;;
        ubuntu) apt-cache policy "$1" 2>/dev/null | grep 'Candidate: [^(]' >/dev/null ;;
        *) return 1 ;;
    esac
}
installed() {
    case $DISTRO in
        arch) pacman -Q "$1" >/dev/null 2>&1 ;;
        ubuntu) [ "$(dpkg-query -W -f '${db:Status-Status}' "$1" 2>/dev/null)" = installed ] ;;
        *) return 1 ;;
    esac
}
pkg_add() {
    case $DISTRO in
        arch) sudo pacman -S --needed --noconfirm "$@" ;;
        ubuntu) sudo env DEBIAN_FRONTEND=noninteractive apt-get install -y "$@" ;;
    esac
}

# This distro's names for the table rows whose command is not on PATH yet.
wanted_packages() {
    local cmd arch ubuntu group p
    while read -r cmd arch ubuntu group; do
        [ "$group" = gui ] && [ "$GUI" = 0 ] && continue
        case $DISTRO in arch) p=$arch ;; ubuntu) p=$ubuntu ;; *) continue ;; esac
        [ "$p" = - ] && continue
        if [ "$cmd" = - ]; then installed "$p" && continue; else has "$cmd" && continue; fi
        echo "$p"
    done < <(rows "$PACKAGES")
}

#==============================================================================
# Steps
#==============================================================================
# Each runs in its own subshell with `set -e`: the first error ends that step
# and the run moves on to the next one. The summary at the end lists both.

step_packages() {
    [ "$DISTRO" != unknown ] || { warn "not Arch or Ubuntu: install the table's tools yourself"; return 1; }
    [ "$DISTRO" != ubuntu ] || quietly sudo apt-get update

    local want=() avail=() absent=() p real link
    mapfile -t want < <(wanted_packages)
    for p in "${want[@]}"; do
        if available "$p"; then avail+=("$p"); else absent+=("$p"); fi
    done
    [ ${#absent[@]} -eq 0 ] || say "not in the $DISTRO repos (upstream may cover them): ${absent[*]}"
    if [ ${#avail[@]} -eq 0 ]; then
        say "nothing new"
    else
        say "${avail[*]}"
        # One transaction is fast. If one package breaks it, the rest go in
        # one by one, so a single conflict costs one tool and not all of them.
        if ! quietly pkg_add "${avail[@]}"; then
            warn "that failed as a whole; one at a time:"
            for p in "${avail[@]}"; do quietly pkg_add "$p" || warn "could not install $p"; done
            # Arch installs from the package list it last downloaded, and
            # mirrors drop old versions: a 404 above means that list is stale.
            [ "$DISTRO" != arch ] || say "if that was a 404: sudo pacman -Syu, then run this again"
        fi
    fi

    # Debian and Ubuntu ship fd and bat as fdfind and batcat. fzf previews run
    # in a non-interactive shell, where an alias does not exist, so the real
    # names go on PATH as symlinks.
    for p in fdfind:fd batcat:bat; do
        real=${p%:*} link=${p#*:}
        if ! has "$link" && has "$real"; then
            ln -sf "$(command -v "$real")" "$BIN/$link"
            say "linked $link -> $real"
        fi
    done
}

step_upstream() {
    local cmd min fn have failed=0
    # The table comes in on fd 3, so nothing an installer runs can eat it.
    while read -r cmd min fn <&3; do
        if has "$cmd"; then
            [ "$min" = - ] && continue
            have=$(version_of "$cmd")
            at_least "$have" "$min" && continue
            say "$cmd ${have:-?} is older than $min: installing the current release"
        else
            say "$cmd: not packaged here, installing the current release"
        fi
        "$fn" || { warn "$cmd: install failed"; failed=1; }
    done 3< <(rows "$UPSTREAM")
    return "$failed"
}

# The installers. && chains, because errexit is off inside a function called
# from a condition, and a failed download must not go on to link anything.
up_nvim() {
    local a tmp
    a=$(arch_of x86_64 arm64) && tmp=$(mktemp -d) &&
        fetch "https://github.com/neovim/neovim/releases/latest/download/nvim-linux-$a.tar.gz" | tar -xz -C "$tmp" &&
        rm -rf "$OPT/nvim" && mkdir -p "$OPT" && mv "$tmp/nvim-linux-$a" "$OPT/nvim" && rmdir "$tmp" &&
        ln -sf "$OPT/nvim/bin/nvim" "$BIN/nvim"
}
up_tree_sitter() {
    local a
    a=$(arch_of x64 arm64) &&
        fetch "https://github.com/tree-sitter/tree-sitter/releases/latest/download/tree-sitter-linux-$a.gz" |
        gunzip >"$BIN/tree-sitter.new" && chmod +x "$BIN/tree-sitter.new" && mv "$BIN/tree-sitter.new" "$BIN/tree-sitter"
}
up_fzf() {
    local a tag
    a=$(arch_of amd64 arm64) && tag=$(latest_tag junegunn/fzf) &&
        fetch "https://github.com/junegunn/fzf/releases/download/$tag/fzf-${tag#v}-linux_$a.tar.gz" | tar -xz -C "$BIN" fzf
}
up_starship() {
    local a
    a=$(arch_of x86_64 aarch64) &&
        fetch "https://github.com/starship/starship/releases/latest/download/starship-$a-unknown-linux-musl.tar.gz" |
        tar -xz -C "$BIN" starship
}
up_lazygit() {
    local a tag
    a=$(arch_of x86_64 arm64) && tag=$(latest_tag jesseduffield/lazygit) &&
        fetch "https://github.com/jesseduffield/lazygit/releases/download/$tag/lazygit_${tag#v}_linux_$a.tar.gz" |
        tar -xz -C "$BIN" lazygit
}
# gh from GitHub's own apt repository, as GitHub documents it, so that apt
# keeps it current: the archive's copy is too old for today's github.com.
up_gh() {
    local key=/etc/apt/keyrings/githubcli-archive-keyring.gpg
    has apt-get || return 1
    sudo mkdir -p -m 755 /etc/apt/keyrings &&
        fetch https://cli.github.com/packages/githubcli-archive-keyring.gpg | sudo tee "$key" >/dev/null &&
        sudo chmod go+r "$key" &&
        echo "deb [arch=$(dpkg --print-architecture) signed-by=$key] https://cli.github.com/packages stable main" |
        sudo tee /etc/apt/sources.list.d/github-cli.list >/dev/null &&
        quietly sudo apt-get update && quietly pkg_add gh
}
up_uv() { fetch https://astral.sh/uv/install.sh | sh -s -- --quiet --no-modify-path; }
up_rustup() { fetch https://sh.rustup.rs | sh -s -- -y --quiet --no-modify-path --default-toolchain none; }

step_link() {
    has stow || { warn "stow is not installed"; return 1; }
    local backup rel moved=0
    backup=$HOME/.dotfiles-backup/$(date +%Y-%m-%d_%H%M%S)

    # Anything real where a link has to go is moved to the backup folder first;
    # nothing is deleted. .tmux.conf is not in the repo, but tmux reads it in
    # preference to ~/.config/tmux/tmux.conf, so it has to go as well.
    while IFS= read -r rel; do
        [ -e "$HOME/$rel" ] || [ -L "$HOME/$rel" ] || continue
        ours "$rel" && continue
        mkdir -p "$backup/$(dirname "$rel")"
        mv "$HOME/$rel" "$backup/$rel"
        say "moved ~/$rel aside"
        moved=1
    done < <(stow_targets; echo .tmux.conf)
    [ "$moved" = 0 ] || say "everything moved is in ${backup/#$HOME/\~}"

    # --no-folding links each file, never a whole folder, so whatever a
    # program writes next to its config stays out of the repo.
    (cd "$DOTFILES" && stow --no-folding --restow -t "$HOME" .)

    # A file deleted from the repo leaves its link behind, pointing nowhere.
    # Remove those, and only those: broken, and pointing into this repo.
    local link
    while IFS= read -r link; do
        case $(readlink -m "$link") in
            "$DOTFILES"/*) rm "$link" && say "removed ${link/#$HOME/\~}, gone from the repo" ;;
        esac
    done < <(find "$HOME" -maxdepth 1 -xtype l 2>/dev/null; find "$HOME/.config" -maxdepth 5 -xtype l 2>/dev/null)

    # git writes `--global` settings to ~/.gitconfig only while that file
    # exists. Without it they would go to ~/.config/git/config: this repo.
    [ -e "$HOME/.gitconfig" ] || : >"$HOME/.gitconfig"
    say "linked"
}

step_shell() {
    has zsh || { warn "zsh is not installed"; return 1; }
    local out zsh_path

    # .zshrc installs zinit and the plugins on its first start. Do that start
    # now, so the first terminal you open does not sit waiting on git. In a
    # pseudo-terminal, because that is what an interactive zsh expects. The
    # burst loads the turbo plugins at once rather than after the first prompt
    # (which never comes here), so their errors show up below as well.
    # zinit fetches a missing plugin per start, not all of them at once, so
    # start until a start downloads nothing; that last start is the clean one.
    local init='whence @zinit-scheduler >/dev/null && @zinit-scheduler burst' _
    run_zsh() {
        if has script; then script -qec "zsh -ic '$init'" /dev/null 2>&1; else zsh -ic "$init" 2>&1 </dev/null; fi
    }
    # A real terminal type even under ssh -T, cron or a container, which
    # give none or `dumb`; zinit and starship both complain about those.
    local term=${TERM:-}
    case ${TERM:-dumb} in dumb) term=xterm-256color ;; esac
    for _ in 1 2 3 4 5 6 7 8; do
        out=$(TERM=$term run_zsh | tr -d '\r') || true
        case $out in *Downloading* | *"first start"*) ;; *) break ;; esac
    done
    if [ -n "$out" ]; then
        warn "zsh says this on start:"
        printf '%s\n' "$out" | sed 's/^/      /' >&2
    fi
    if [ -r "$DATA/zinit/zinit.git/zinit.zsh" ]; then say "zinit and plugins: ready"; else warn "zinit is missing"; fi

    completion gh gh completion -s zsh
    # New completion files are only seen once compinit rebuilds its cache.
    rm -f "${XDG_CACHE_HOME:-$HOME/.cache}"/zsh/zcompdump-*

    zsh_path=$(command -v zsh)
    if [ "$(getent passwd "$USER" | cut -d: -f7)" != "$zsh_path" ]; then
        grep -qxF "$zsh_path" /etc/shells || echo "$zsh_path" | sudo tee -a /etc/shells >/dev/null
        sudo chsh -s "$zsh_path" "$USER" >/dev/null
        say "zsh is your login shell from the next login"
    fi
}

step_podman() {
    has podman || { warn "podman is not installed"; return 1; }
    local flags=() start range

    # A rootless container maps your uid onto 65536 subordinate ids, listed in
    # /etc/subuid and /etc/subgid. Most installers add them; if not, take the
    # first block above every range in use.
    grep -q "^$USER:" /etc/subuid 2>/dev/null || flags+=(--add-subuids)
    grep -q "^$USER:" /etc/subgid 2>/dev/null || flags+=(--add-subgids)
    if [ ${#flags[@]} -gt 0 ]; then
        start=$({ cat /etc/subuid /etc/subgid 2>/dev/null || true; } |
            awk -F: '$2 + $3 > m { m = $2 + $3 } END { print (m > 100000 ? m : 100000) }')
        range=$start-$((start + 65535))
        if [ ${#flags[@]} = 2 ]; then
            sudo usermod --add-subuids "$range" --add-subgids "$range" "$USER"
        else
            sudo usermod "${flags[0]}" "$range" "$USER"
        fi
        podman system migrate >/dev/null 2>&1 || true
        say "subordinate ids $range"
    fi
    # Short names (podman run nginx) resolve on Docker Hub: a stowed drop-in,
    # ~/.config/containers/registries.conf.d/docker-hub.conf.
    local rootless
    if rootless=$(podman info --format '{{.Host.Security.Rootless}}' 2>/dev/null); then
        say "podman works; rootless: $rootless"
    else
        warn "podman info fails: run it to see why"
        return 1
    fi
}

step_git() {
    has git || { warn "git is not installed"; return 1; }
    local name email key=$HOME/.ssh/id_ed25519 signers=$HOME/.ssh/allowed_signers line

    # See step_link: --global must never reach ~/.config/git/config.
    [ -e "$HOME/.gitconfig" ] || : >"$HOME/.gitconfig"

    # Name and email live in ~/.gitconfig on this machine, never in the repo.
    name=${GIT_NAME:-$(git config --global user.name || true)}
    email=${GIT_EMAIL:-$(git config --global user.email || true)}
    [ -n "$name" ] || name=$(ask "Your name, for git commits")
    [ -n "$email" ] || email=$(ask "Your email, for git commits")
    if [ -z "$name" ] || [ -z "$email" ]; then
        warn "no name or email: commits will fail until you run ./install.sh git"
        return 1
    fi
    git config --global user.name "$name"
    git config --global user.email "$email"
    say "$name <$email>"

    # One key does two jobs: ssh to GitHub, and signing commits.
    if [ ! -f "$key.pub" ] && confirm "Create an SSH key (ed25519) for GitHub and for signing commits?"; then
        mkdir -p "$HOME/.ssh" && chmod 700 "$HOME/.ssh"
        ssh-keygen -t ed25519 -C "$email" -f "$key" </dev/tty # asks for a passphrase
    fi
    if [ ! -f "$key.pub" ]; then
        say "no ~/.ssh/id_ed25519: commits stay unsigned (./install.sh git to change that)"
        return 0
    fi

    # Signing is switched on here, per machine, and not in the repo's config:
    # commit.gpgsign without a key would make every commit on a fresh machine
    # fail. The format (ssh) and the allowed_signers path are in the repo.
    git config --global user.signingkey "$key.pub"
    git config --global commit.gpgsign true
    git config --global tag.gpgsign true
    # Lets `git log --show-signature` check your own signatures locally.
    line="$email namespaces=\"git\" $(cut -d' ' -f1,2 "$key.pub")"
    grep -qxF "$line" "$signers" 2>/dev/null || printf '%s\n' "$line" >>"$signers"
    say "commits and tags signed with ${key/#$HOME/\~}.pub"

    # GitHub has to be told the key twice: once to accept it for ssh, once to
    # show your signed commits as Verified. Both need gh's extra scopes.
    has gh || { warn "gh is not installed: add the key on github.com yourself"; return 0; }
    gh_has_key() { gh ssh-key list 2>/dev/null | grep -F "$(cut -d' ' -f2 "$key.pub")" | grep -w "$1" >/dev/null; }
    if gh auth status -h github.com >/dev/null 2>&1 && gh_has_key authentication && gh_has_key signing; then
        say "GitHub: key already there, for ssh and for signing"
        return 0
    fi
    if ! confirm "Log in to GitHub with gh and upload this key, for ssh and for signing?"; then
        say "GitHub skipped: rerun ./install.sh git when you want it"
        return 0
    fi
    if gh auth status -h github.com >/dev/null 2>&1; then
        gh auth refresh -h github.com -s admin:public_key,admin:ssh_signing_key
    else
        gh auth login -h github.com --git-protocol ssh --web --skip-ssh-key -s admin:public_key,admin:ssh_signing_key
    fi
    gh config set -h github.com git_protocol ssh
    local type
    for type in authentication signing; do
        if gh_has_key "$type"; then
            say "GitHub: $type key already there"
        else
            gh ssh-key add "$key.pub" --type "$type" --title "$(hostname)"
        fi
    done
}

step_toolchains() {
    if has rustup; then
        if ! rustup default >/dev/null 2>&1; then
            say "Rust: installing the stable toolchain"
            quietly rustup toolchain install stable --profile minimal
            quietly rustup default stable
        fi
        # rust-analyzer from rustup, not Mason: rustaceanvim wants the one built
        # with the same toolchain as your project.
        quietly rustup component add rustfmt clippy rust-analyzer
        # rustup's proxies are rustup itself under another name. Arch's
        # package ships no rust-analyzer proxy, so make one in ~/.local/bin.
        if ! has rust-analyzer; then
            ln -sf "$(command -v rustup)" "$BIN/rust-analyzer"
        fi
        say "Rust: $(rustc --version 2>/dev/null || echo '?'), rust-analyzer"
    fi
    completion rustup rustup completions zsh
    completion cargo rustup completions zsh cargo
    completion uv uv generate-shell-completion zsh
    completion uvx uvx --generate-shell-completion zsh
    # fnm is not installed by this script; if you add it, it gets completion.
    completion fnm fnm completions --shell zsh
}

step_nvim() {
    has nvim || { warn "nvim is not installed"; return 1; }
    at_least "$(version_of nvim)" 0.12 || { warn "nvim $(version_of nvim) is too old: this config needs 0.12"; return 1; }
    local lua log=$STATE/nvim.log rc

    # Everything the first start of Neovim would otherwise do in the
    # background, done now and waited for. Neovim reads init.lua first, so
    # vim.pack has installed the plugins by the time this runs; the lists of
    # parsers, servers and formatters are read from the config itself.
    lua=$(mktemp --suffix=.lua)
    cat >"$lua" <<'LUA'
local function report(msg) io.stdout:write("\n[dotfiles] " .. msg .. "\n") end
local ok = true

local function section(name, fn)
  local good, err = pcall(fn)
  if not good then
    ok = false
    report(name .. " failed: " .. tostring(err))
  end
end

-- Parsers. ui.lua has started building them already, and install() waits for
-- anything in flight, so this returns once every parser in the list exists.
section("treesitter", function()
  local ts = require("nvim-treesitter")
  if vim.g.treesitter_parsers then
    ok = ts.install(vim.g.treesitter_parsers):wait(1800000) and ok
  end
  report(("treesitter: %d parsers"):format(#ts.get_installed()))
end)

-- Mason: the servers in mason-lspconfig's ensure_installed (which it skips
-- when headless), each conform formatter not already on PATH, and codelldb
-- for rustaceanvim. rustfmt comes with the Rust toolchain, not from Mason.
section("mason", function()
  local registry = require("mason-registry")
  registry.refresh()
  local want, seen = {}, {}
  local function add(name)
    if seen[name] or not registry.has_package(name) then return end
    seen[name] = true
    if not registry.get_package(name):is_installed() then table.insert(want, name) end
  end
  local to_package = require("mason-lspconfig").get_mappings().lspconfig_to_package
  for _, server in ipairs(require("mason-lspconfig.settings").current.ensure_installed) do
    add(to_package[server] or server)
  end
  for _, f in ipairs(require("conform").list_all_formatters()) do
    if not f.available and f.command ~= "rustfmt" then add(f.command) end
  end
  add("codelldb")
  if #want > 0 then
    report("mason: installing " .. table.concat(want, " "))
    vim.cmd("MasonInstall " .. table.concat(want, " ")) -- blocks when headless
  end
  local installed = registry.get_installed_package_names()
  table.sort(installed)
  report("mason: " .. table.concat(installed, " "))
  local missing = {}
  for _, f in ipairs(require("conform").list_all_formatters()) do
    if not f.available then table.insert(missing, f.command) end
  end
  if #missing > 0 then report("formatters not found: " .. table.concat(missing, " ")) end
end)

-- A plugin taken out of init.lua stays on disk, and vim.pack writes every
-- plugin it finds on disk back into the lockfile, which is in the repo.
-- Removing those makes the machine match init.lua again.
section("unused plugins", function()
  local stale = {}
  for _, p in ipairs(vim.pack.get()) do
    if not p.active then table.insert(stale, p.spec.name) end
  end
  if #stale > 0 then
    vim.pack.del(stale)
    report("removed plugins no longer in init.lua: " .. table.concat(stale, " "))
  end
end)

vim.cmd(ok and "qa!" or "cq!")
LUA
    say "plugins, parsers, servers, formatters (minutes on a first run)"
    say "log: ${log/#$HOME/\~}"
    timeout 3600 nvim --headless -c "luafile $lua" </dev/null >"$log" 2>&1 && rc=0 || rc=$?
    rm -f "$lua"
    sed -n 's/.*\[dotfiles\] //p' "$log" | sed 's/^/    /'
    return "$rc"
}

#==============================================================================
# --check: what is missing, without changing anything
#==============================================================================
check() {
    local cmd arch ubuntu group min fn have rel bad=0
    printf '\n\033[1;34m==>\033[0m \033[1mcommands\033[0m\n'
    while read -r cmd arch ubuntu group; do
        [ "$cmd" = - ] && continue
        [ "$group" = gui ] && [ "$GUI" = 0 ] && continue
        has "$cmd" || { say "missing    $cmd"; bad=1; }
    done < <(rows "$PACKAGES")
    while read -r cmd min fn; do
        { [ "$min" = - ] || ! has "$cmd"; } && continue
        have=$(version_of "$cmd")
        at_least "$have" "$min" || { say "too old    $cmd ${have:-?}, needs $min"; bad=1; }
    done < <(rows "$UPSTREAM")

    printf '\n\033[1;34m==>\033[0m \033[1mlinks\033[0m\n'
    if has stow; then
        while IFS= read -r rel; do
            ours "$rel" || { say "not linked ~/$rel"; bad=1; }
        done < <(stow_targets)
    fi
    # shellcheck disable=SC2088 # the ~ is text, for the reader
    [ -e "$HOME/.tmux.conf" ] && { say "~/.tmux.conf hides ~/.config/tmux/tmux.conf"; bad=1; }

    printf '\n\033[1;34m==>\033[0m \033[1mthe rest\033[0m\n'
    [ -r "$DATA/zinit/zinit.git/zinit.zsh" ] || { say "zinit is not installed"; bad=1; }
    [ "$(getent passwd "$USER" | cut -d: -f7)" = "$(command -v zsh)" ] || { say "your login shell is not zsh"; bad=1; }
    [ -n "$(git config --global user.email 2>/dev/null)" ] || { say "git has no name and email"; bad=1; }
    [ "$(git config --global commit.gpgsign 2>/dev/null)" = true ] || { say "commits are not signed"; bad=1; }
    [ -d "$DATA/nvim/site/pack/core/opt" ] || { say "Neovim plugins are not installed"; bad=1; }

    echo
    if [ "$bad" = 0 ]; then say "nothing missing"; else say "fix all of it: $DOTFILES/install.sh"; fi
    return "$bad"
}

#==============================================================================
# Main
#==============================================================================
usage() { awk 'NR > 1 && /^#/ { if (/shellcheck/) next; sub(/^# ?/, ""); print; next } NR > 1 { exit }' "${BASH_SOURCE[0]}"; }

ONLY=() SKIP=() CHECK=0 ASSUME_YES=0 GUI=auto GIT_NAME="" GIT_EMAIL=""
while [ $# -gt 0 ]; do
    case $1 in
        --skip) IFS=, read -r -a SKIP <<<"${2:-}"; shift ;;
        --skip=*) IFS=, read -r -a SKIP <<<"${1#*=}" ;;
        --check) CHECK=1 ;;
        -y | --yes) ASSUME_YES=1 ;;
        --gui) GUI=1 ;;
        --no-gui) GUI=0 ;;
        --name) GIT_NAME=${2:-}; shift ;;
        --email) GIT_EMAIL=${2:-}; shift ;;
        -h | --help) usage; exit 0 ;;
        -*) echo "unknown option: $1 (try --help)" >&2; exit 2 ;;
        *) ONLY+=("$1") ;;
    esac
    shift
done

for s in "${ONLY[@]}" "${SKIP[@]}"; do
    case " ${STEPS[*]} " in
        *" $s "*) ;;
        *) echo "unknown step: $s (steps: ${STEPS[*]})" >&2; exit 2 ;;
    esac
done

if [ "$GUI" = auto ]; then
    if [ -n "${WAYLAND_DISPLAY:-}${DISPLAY:-}" ]; then GUI=1; else GUI=0; fi
fi

printf '\033[1mdotfiles\033[0m %s, %s\n' "${DOTFILES/#$HOME/\~}" \
    "$(. /etc/os-release 2>/dev/null; echo "${PRETTY_NAME:-unknown system}")"

if [ "$CHECK" = 1 ]; then
    check
    exit $?
fi
mkdir -p "$BIN" "$STATE"

run=()
for s in "${STEPS[@]}"; do
    [ ${#ONLY[@]} -eq 0 ] || [[ " ${ONLY[*]} " == *" $s "* ]] || continue
    [[ " ${SKIP[*]-} " == *" $s "* ]] && continue
    run+=("$s")
done

# sudo once, up front, rather than in the middle of a long download.
if [ "$(id -u)" != 0 ] && [[ " ${run[*]} " =~ \ (packages|upstream|shell|podman)\  ]]; then
    printf '\n\033[1;34m==>\033[0m \033[1msudo\033[0m, for packages, the login shell and podman\n'
    command sudo -v || warn "no sudo: those parts will fail"
fi

results=() failed=0
for s in "${run[@]}"; do
    printf '\n\033[1;34m==>\033[0m \033[1m%s\033[0m\n' "$s"
    (
        set -e
        "step_$s"
    )
    rc=$?
    if [ "$rc" = 0 ]; then results+=("ok      $s"); else results+=("FAILED  $s"); failed=1; fi
done

printf '\n\033[1;34m==>\033[0m \033[1mdone\033[0m\n'
printf '    %s\n' "${results[@]}"
if [ "$failed" = 1 ]; then
    say "rerun one step after fixing it: ./install.sh <step>"
fi
say "then open a new terminal, or: exec zsh"
exit "$failed"
