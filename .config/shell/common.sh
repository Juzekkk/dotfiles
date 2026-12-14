#!/bin/sh
# ~/.config/shell/common.sh
#
# Everything that bash and zsh share: aliases, functions, tool settings.
# Sourced by both .bashrc and .zshrc. POSIX sh only -- no arrays, no [[ ]] --
# so it parses in either shell.
#
# THE `##` CONVENTION
# A line starting with `## name: description` registers that command in the
# `?` picker. Add one above anything you want to be able to find later. That
# is the whole mechanism; there is no index to maintain.

has() { command -v "$1" >/dev/null 2>&1; }

#------------------------------------------------------------------------------
# Tool settings
#------------------------------------------------------------------------------
export EDITOR=nvim VISUAL=nvim
export SCRAPEGRAPHAI_TELEMETRY_ENABLED=false

# LC_ALL overrides every other LC_* setting, including on the far side of an
# ssh connection if the client forwards it. On a machine where the locale was
# never generated every command then prints `setlocale: cannot change locale`.
# So set it only where it exists.
if locale -a 2>/dev/null | grep -qiE '^en_US\.utf-?8$'; then
    export LANG=en_US.UTF-8 LC_ALL=en_US.UTF-8
fi

# bat as the man pager. MANROFFOPT=-c works around groff colour escapes.
has bat && export MANPAGER="sh -c 'col -bx | bat -l man -p'" MANROFFOPT="-c"
# Only set if present, so git keeps working on a machine without delta.
has delta && export GIT_PAGER=delta

#------------------------------------------------------------------------------
# fzf
#------------------------------------------------------------------------------
# --color=16 makes fzf use the terminal's own ANSI palette, so it follows
# whatever theme the terminal has instead of hard-coding hex values per machine.
#
# Previews run in a non-interactive subshell, so aliases do NOT exist there.
# That is why previews call real binaries. Ubuntu names them batcat/fdfind;
# install.sh symlinks bat/fd into ~/.local/bin so these previews work there too.
if has fzf; then
    has fd && export FZF_DEFAULT_COMMAND='fd --type f --hidden --follow --exclude .git'
    export FZF_DEFAULT_OPTS="--height=60% --layout=reverse --border --info=inline --color=16 --bind=ctrl-/:toggle-preview,ctrl-u:preview-half-page-up,ctrl-d:preview-half-page-down,alt-a:select-all,alt-d:deselect-all"
    export FZF_CTRL_T_OPTS="--walker-skip=.git,node_modules,target,.venv,__pycache__ --preview 'bat -n --color=always --line-range :300 {} 2>/dev/null || ls -la {}'"
    export FZF_ALT_C_OPTS="--walker-skip=.git,node_modules,target,.venv --preview 'eza --tree --level=2 --color=always {} 2>/dev/null || ls {}'"
fi

#------------------------------------------------------------------------------
# Aliases
#------------------------------------------------------------------------------
# Guarded, so a machine without the tool keeps the plain command.
# Deliberately NOT aliased: find->fd and grep->rg. Their flags differ, so the
# alias breaks every command you paste from elsewhere. Type rg and fd directly.
if has eza; then
    alias ls='eza --group-directories-first'
    alias ll='eza -l --git --group-directories-first'
    alias lt='eza --tree --level=2'
else
    alias ls='ls --color=auto'
    alias ll='ls -lh --color=auto'
fi
has bat && alias cat='bat --paging=never'
has nvim && alias vim='nvim'

alias c='clear'
alias gl='git log --oneline --decorate --graph --all'
alias gs='git status --short --branch'
alias st='systemctl-tui'
alias replay="obs --startreplaybuffer --minimize-to-tray >/dev/null 2>&1 &"
alias camera="mpv --profile=low-latency --untimed --window-scale=0.60 --ovc=nvenc /dev/video0 >/dev/null 2>&1 &"

## ae: activate .venv in the current directory
alias ae='. .venv/bin/activate'
## de: deactivate the current venv
alias de='deactivate'
## mkvenv: create .venv with python -m venv and activate it
alias mkvenv='python -m venv .venv && . .venv/bin/activate'
## uvvenv: create .venv with uv and activate it
alias uvvenv='uv venv && . .venv/bin/activate'

## ta: attach to a named tmux session
alias ta='tmux attach -t'
## tls: list tmux sessions
alias tls='tmux ls'
## tn: new named tmux session
alias tn='tmux new -s'
## tk: kill a named tmux session
alias tk='tmux kill-session -t'

## diskuse: disk usage of the current filesystem
alias diskuse='df -h .'
## bigfiles: the 20 largest files under the current directory
alias bigfiles='find . -type f -size +100M -exec du -h {} + 2>/dev/null | sort -rh | head -20'
## bigmodels: the 20 largest model checkpoints under the current directory
alias bigmodels='find . \( -name "*.pt" -o -name "*.pth" -o -name "*.safetensors" -o -name "*.ckpt" -o -name "*.bin" \) -exec du -h {} + 2>/dev/null | sort -rh | head -20'

## checkcuda: CUDA-related environment variables
alias checkcuda='env | grep -i cuda'
## checkgpu: does torch see the GPU
alias checkgpu='python -c "import torch; print(f\"CUDA: {torch.cuda.is_available()}\"); print(f\"Device: {torch.cuda.get_device_name(0)}\") if torch.cuda.is_available() else None"'
## checkenv: python, pip and torch versions in one line
alias checkenv='python --version && pip --version && python -c "import torch; print(f\"PyTorch {torch.__version__}, CUDA {torch.cuda.is_available()}\")" 2>/dev/null'

#------------------------------------------------------------------------------
# Functions
#------------------------------------------------------------------------------

## mcp: copy a file, creating the destination directory first
mcp() { mkdir -p "$(dirname "$2")" && cp "$@"; }

## gpus: GPU utilisation and memory, one line per card
gpus() {
    has nvidia-smi || { echo "nvidia-smi not found" >&2; return 1; }
    nvidia-smi --query-gpu=index,name,utilization.gpu,memory.used,memory.total,temperature.gpu --format=csv,noheader
}

## psg: search running processes by name
psg() { ps aux | grep -v grep | grep -i "$1"; }

## memhogs: the ten processes using the most memory
memhogs() { ps aux --sort=-%mem 2>/dev/null | head -11 || ps aux -m | head -11; }

## trainenv: tmux session with three panes: shell, nvidia-smi, htop
trainenv() {
    name="${1:-train}"
    tmux new-session -d -s "$name"
    tmux split-window -h -t "$name"
    tmux split-window -v -t "$name"
    tmux send-keys -t "$name:0.1" 'watch -n1 nvidia-smi' C-m
    tmux send-keys -t "$name:0.2" 'htop' C-m
    tmux select-pane -t "$name:0.0"
    tmux attach -t "$name"
}

## syncto: rsync a local path up to a remote host
syncto() {
    [ -z "$1" ] || [ -z "$2" ] && { echo "Usage: syncto <host> <remote_path> [local_path]"; return 1; }
    rsync -avhP "${3:-.}" "$1:$2"
}

## syncfrom: rsync a remote path down from a host
syncfrom() {
    [ -z "$1" ] || [ -z "$2" ] && { echo "Usage: syncfrom <host> <remote_path> [local_path]"; return 1; }
    rsync -avhP "$1:$2" "${3:-.}"
}

#------------------------------------------------------------------------------
# fzf pickers
#------------------------------------------------------------------------------

## fkill: pick processes and kill them (fkill 9 for SIGKILL)
fkill() {
    pids=$(ps -eo pid,user,%cpu,%mem,etime,cmd --sort=-%cpu |
        fzf --multi --header-lines=1 --preview 'ps -o pid,ppid,etime,cmd -p {1}' | awk '{print $1}')
    [ -n "$pids" ] && echo "$pids" | xargs kill -"${1:-15}"
}

## gkill: pick a process holding GPU memory and kill it
gkill() {
    has nvidia-smi || { echo "nvidia-smi not found" >&2; return 1; }
    pid=$(nvidia-smi --query-compute-apps=pid,process_name,used_memory --format=csv,noheader |
        fzf --preview 'ps -o pid,user,etime,cmd -p {1}' | cut -d, -f1)
    [ -n "$pid" ] && kill "$pid"
}

## ts: pick a tmux session, or type a name to create one
ts() {
    s=$(tmux list-sessions -F '#S' 2>/dev/null |
        fzf --print-query --preview 'tmux capture-pane -ep -t {}' | tail -1)
    [ -z "$s" ] && return
    if [ -n "$TMUX" ]; then
        tmux switch-client -t "$s" 2>/dev/null || { tmux new -ds "$s" && tmux switch-client -t "$s"; }
    else
        tmux new -As "$s"
    fi
}

## fvenv: find a virtualenv under this tree or ~/.venvs and activate it
fvenv() {
    v=$( { fd -H -t d '^\.?venv$' . 2>/dev/null; ls -d "$HOME"/.venvs/*/ 2>/dev/null; } |
        fzf --select-1 --exit-0)
    [ -n "$v" ] && . "${v%/}/bin/activate"
}

## fssh: pick a host from ~/.ssh/config and connect
fssh() {
    h=$(awk '/^Host /{for(i=2;i<=NF;i++) if($i !~ /[*?]/) print $i}' "$HOME/.ssh/config" 2>/dev/null | fzf)
    [ -n "$h" ] && ssh "$h"
}

## fpkg: search and install packages (pacman or apt)
fpkg() {
    if has pacman; then
        pacman -Slq | fzf --multi --preview 'pacman -Si {1}' | xargs -ro sudo pacman -S --needed
    elif has apt-cache; then
        apt-cache pkgnames | sort | fzf --multi --preview 'apt-cache show {1}' | xargs -r sudo apt install -y
    fi
}

## frg: ripgrep the project, preview matches, open the chosen one in $EDITOR
frg() {
    rg --color=always --line-number --no-heading --smart-case "${*:-}" |
        fzf --ansi --delimiter : \
            --preview 'bat --color=always {1} --highlight-line {2}' \
            --preview-window 'up,60%,+{2}+3/3' \
            --bind "enter:become($EDITOR {1} +{2})"
}

## fman: pick a man page and read it
# `man -k .` prints `name (section) - description`, so the section is field 2
# and has to come first on the man command line, otherwise you get whichever
# section wins by default -- printf(1) instead of printf(3).
fman() {
    man -k . 2>/dev/null |
        fzf --preview 'man $(echo {2} | tr -d "()") {1} 2>/dev/null' |
        awk '{gsub(/[()]/, "", $2); print $2, $1}' | xargs -r man
}

#------------------------------------------------------------------------------
# Discoverability
#------------------------------------------------------------------------------

## cmds: pick one of your own commands and put it on the command line
# Reads the `## name: description` comments out of these files. Nothing to
# keep in sync: write the comment, the command shows up here.
cmds() {
    grep -h '^## ' \
        "$HOME/.config/shell/common.sh" \
        "$HOME/.zshrc" "$HOME/.bashrc" \
        "$HOME/.config/zsh/plugins/"*.zsh 2>/dev/null |
        sed 's/^## //' | sort |
        fzf --delimiter=':' --with-nth=1,2 \
            --preview 'echo {2..}' --preview-window=down,3,wrap \
            --header 'your own commands' |
        cut -d: -f1
}

## doctor: list tools this config uses that are missing, and how to install them
doctor() {
    missing=""
    for t in fzf fd rg bat eza zoxide delta git stow tmux nvim tldr; do
        has "$t" || missing="$missing $t"
    done
    has starship || has oh-my-posh || missing="$missing starship"

    # fzf older than 0.48 has no `fzf --zsh` / `fzf --bash`, so the shells fall
    # back to the distro key-binding scripts and lose the newer flags.
    if has fzf && ! fzf --zsh </dev/null >/dev/null 2>&1; then
        echo "fzf $(fzf --version | cut -d' ' -f1) is too old for shell integration (need 0.48+)."
        echo "  ~/dotfiles/install.sh    installs a current one into ~/.local/bin"
    fi

    if [ -z "$missing" ]; then
        echo "All tools present."
        return 0
    fi
    echo "Missing:$missing"
    if has pacman; then
        echo "  sudo pacman -S --needed$missing"
    elif has apt-get; then
        echo "  ~/dotfiles/install.sh    (handles the fd/bat renames and the old fzf on Ubuntu)"
    fi
}
