#!/bin/sh
# ~/.config/shell/common.sh
#
# Everything that bash and zsh share: aliases, functions, tool settings.
# Sourced by both .bashrc and .zshrc. POSIX sh only -- no arrays, no [[ ]] --
# so it parses in either shell.
#
# TWO COMMENT CONVENTIONS DRIVE THE `?` CHEAT SHEET
#   #== Name                      starts a category
#   ## name: what it does         registers a command in that category
# Write the comment, the command shows up under `?` and `??`. There is no
# index to maintain, which is why the old 190-line cheat.sh is gone.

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

# Terminal for the gpg pinentry: signing commits and `gpg --decrypt` need it.
GPG_TTY=$(tty 2>/dev/null) && export GPG_TTY

# bat as the man pager. MANROFFOPT=-c works around groff colour escapes.
has bat && export MANPAGER="sh -c 'col -bx | bat -l man -p'" MANROFFOPT="-c"
# Only set if present, so git keeps working on a machine without delta.
has delta && export GIT_PAGER=delta

# Tokens and anything else that must not live in a git repository.
# chmod 600 ~/.config/secrets.env
[ -r "$HOME/.config/secrets.env" ] && . "$HOME/.config/secrets.env"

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
    export FZF_CTRL_T_OPTS="--walker-skip=.git,node_modules,target,.venv,__pycache__,.terraform --preview 'bat -n --color=always --line-range :300 {} 2>/dev/null || ls -la {}'"
    export FZF_ALT_C_OPTS="--walker-skip=.git,node_modules,target,.venv,.terraform --preview 'eza --tree --level=2 --color=always {} 2>/dev/null || ls {}'"
fi

#== Files
# Guarded, so a machine without the tool keeps the plain command.
# Deliberately NOT aliased: find->fd and grep->rg. Their flags differ, so the
# alias breaks every command you paste from elsewhere. Type rg and fd directly.
# Registered once, above the branch: `?` reads the file as text, so a `##` line
# inside each arm of an if/else would list the same name twice.
## ls: directory listing, directories first
## ll: long listing, hidden files included (plus git status under eza)
## la: listing including hidden files
## l: short listing
## lt: directory tree, two levels deep
if has eza; then
    alias ls='eza --group-directories-first'
    alias ll='eza -la --git --group-directories-first'
    alias la='eza -a --group-directories-first'
    alias l='eza --group-directories-first'
    alias lt='eza --tree --level=2'
else
    alias ls='ls --color=auto'
    alias ll='ls -alF --color=auto'
    alias la='ls -A --color=auto'
    alias l='ls -CF --color=auto'
    alias lt='ls -R'
fi
alias grep='grep --color=auto'
has bat && alias cat='bat --paging=never'
has nvim && alias vim='nvim'

## ..: up one directory
alias ..='cd ..'
## ...: up two directories
alias ...='cd ../..'

# -i and -I ask before destroying something. -I asks once for a whole batch
# instead of once per file, which is the version people do not learn to ignore.
alias cp='cp -i'
alias mv='mv -i'
alias rm='rm -I'

## mkcd: create a directory, parents included, and cd into it
mkcd() { mkdir -p "$1" && cd "$1" || return; }

## mcp: copy a file, creating the destination directory first
mcp() { mkdir -p "$(dirname "$2")" && cp "$@"; }

## extract: unpack any archive; extract <file>
extract() {
    [ -f "$1" ] || { echo "No such file: $1" >&2; return 1; }
    case "$1" in
        *.tar.bz2|*.tbz2) tar xjf "$1" ;;
        *.tar.gz|*.tgz)   tar xzf "$1" ;;
        *.tar.xz|*.txz)   tar xJf "$1" ;;
        *.tar.zst)        tar --zstd -xf "$1" ;;
        *.tar)            tar xf "$1" ;;
        *.bz2)            bunzip2 "$1" ;;
        *.gz)             gunzip "$1" ;;
        *.xz)             unxz "$1" ;;
        *.zst)            unzstd "$1" ;;
        *.zip)            unzip "$1" ;;
        *.7z)             7z x "$1" ;;
        *.rar)            unrar x "$1" ;;
        *) echo "Unsupported format: $1" >&2; return 1 ;;
    esac
}

## dus: size of each subdirectory, sorted; dus [dir]
dus() { du -h --max-depth=1 "${1:-.}" 2>/dev/null | sort -h; }

## diskuse: disk usage of the current filesystem
alias diskuse='df -h .'
## bigfiles: the 20 largest files under the current directory
alias bigfiles='find . -type f -size +100M -exec du -h {} + 2>/dev/null | sort -rh | head -20'
## bigmodels: the 20 largest model checkpoints under the current directory
alias bigmodels='find . \( -name "*.pt" -o -name "*.pth" -o -name "*.safetensors" -o -name "*.ckpt" -o -name "*.bin" \) -exec du -h {} + 2>/dev/null | sort -rh | head -20'

#== Git
## g: git
alias g=git
## gl: log, one coloured line per commit
alias gl="git log --pretty=format:'%C(yellow)%h %Cred%ad %Cblue%an%Cgreen%d %Creset%s' --date=short"
## glg: commit graph with author and time (add --all for every branch)
alias glg="git log --graph --pretty=format:'%C(yellow)%h%C(reset) %C(green)%ad%C(reset) %C(bold blue)%an%C(reset)%C(auto)%d%C(reset) %s' --date=format:'%Y-%m-%d %H:%M'"
## gst: short status with branch and tracking info
alias gst='git status -sb'
## gamend: fold staged changes into the last commit (rewrites history)
alias gamend='git commit --amend --no-edit'
## gundo: undo the last commit, keep the changes staged (not on pushed ones)
alias gundo='git reset --soft HEAD~1'
## gpf: force-push, but refuse if someone else pushed meanwhile
alias gpf='git push --force-with-lease'

## gsw: switch branch through fzf, newest first; gsw [filter]
gsw() {
    git rev-parse --git-dir >/dev/null 2>&1 || return
    b=$(git branch --all --sort=-committerdate --format='%(refname:short)' |
        grep -v -e '/HEAD$' -e '^origin$' |
        fzf --height 50% --query "${1:-}" \
            --preview 'git log -n 30 --color=always --date=short --pretty="format:%C(auto)%cd %h%d %s" {}') || return
    [ -n "$b" ] && git switch "${b#origin/}"
}

## gfix: fixup! commit onto one picked in fzf (then: git rebase -i --autosquash)
gfix() {
    c=$(git log --oneline -n 50 --color=always |
        fzf --ansi --no-sort --height 50% --preview 'git show --stat --color=always {1}' |
        awk '{print $1}')
    [ -n "$c" ] && git commit --fixup="$c"
}

#== Search and pick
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

#== System
## ports: listening sockets with the process holding them
alias ports='ss -tulpn'
## myip: this machine's public IP address
alias myip='curl -s ifconfig.me; echo'
## topmem: the 15 processes using the most memory
alias topmem='ps aux --sort=-%mem | head -15'
## topcpu: the 15 processes using the most CPU
alias topcpu='ps aux --sort=-%cpu | head -15'
## psg: search running processes by name
psg() { ps aux | grep -v grep | grep -i "$1"; }

## fkill: pick processes and kill them (fkill 9 for SIGKILL)
fkill() {
    pids=$(ps -eo pid,user,%cpu,%mem,etime,cmd --sort=-%cpu |
        fzf --multi --header-lines=1 --preview 'ps -o pid,ppid,etime,cmd -p {1}' | awk '{print $1}')
    [ -n "$pids" ] && echo "$pids" | xargs kill -"${1:-15}"
}

## serve: HTTP server for the current directory; serve [port]
serve() { python3 -m http.server "${1:-8000}"; }

## jcurl: GET a URL and pretty-print the JSON; jcurl <url> [curl options]
jcurl() { curl -fsSL "$@" | jq .; }

## alert: desktop notification when a long command finishes (sleep 10; alert)
# $? has to be read on the very first line, before anything else clobbers it.
alert() {
    rc=$?
    has notify-send || { echo "notify-send not installed" >&2; return 1; }
    last=$(fc -ln -1 2>/dev/null | sed -e 's/^[[:space:]]*//' -e 's/[;&|][[:space:]]*alert$//')
    notify-send --urgency=low \
        -i "$([ "$rc" = 0 ] && echo terminal || echo error)" "${last:-command finished}"
}

## sshkeys: keys currently loaded in the ssh agent
alias sshkeys='ssh-add -l'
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

#== tmux
## ta: attach to a named tmux session
alias ta='tmux attach -t'
## tls: list tmux sessions
alias tls='tmux ls'
## tn: new named tmux session
alias tn='tmux new -s'
## tk: kill a named tmux session
alias tk='tmux kill-session -t'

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

#== Python
## ae: activate .venv in the current directory
alias ae='. .venv/bin/activate'
## de: deactivate the current venv
alias de='deactivate'
## mkvenv: create .venv with python -m venv and activate it
alias mkvenv='python -m venv .venv && . .venv/bin/activate'
## uvvenv: create .venv with uv and activate it
alias uvvenv='uv venv && . .venv/bin/activate'
## checkenv: python, pip and torch versions in one line
alias checkenv='python --version && pip --version && python -c "import torch; print(f\"PyTorch {torch.__version__}, CUDA {torch.cuda.is_available()}\")" 2>/dev/null'

## fvenv: find a virtualenv under this tree or ~/.venvs and activate it
fvenv() {
    v=$( { fd -H -t d '^\.?venv$' . 2>/dev/null; ls -d "$HOME"/.venvs/*/ 2>/dev/null; } |
        fzf --select-1 --exit-0)
    [ -n "$v" ] && . "${v%/}/bin/activate"
}

#== GPU
## checkcuda: CUDA-related environment variables
alias checkcuda='env | grep -i cuda'
## checkgpu: does torch see the GPU
alias checkgpu='python -c "import torch; print(f\"CUDA: {torch.cuda.is_available()}\"); print(f\"Device: {torch.cuda.get_device_name(0)}\") if torch.cuda.is_available() else None"'

## gpus: GPU utilisation and memory, one line per card
gpus() {
    has nvidia-smi || { echo "nvidia-smi not found" >&2; return 1; }
    nvidia-smi --query-gpu=index,name,utilization.gpu,memory.used,memory.total,temperature.gpu --format=csv,noheader
}

## gkill: pick a process holding GPU memory and kill it
gkill() {
    has nvidia-smi || { echo "nvidia-smi not found" >&2; return 1; }
    pid=$(nvidia-smi --query-compute-apps=pid,process_name,used_memory --format=csv,noheader |
        fzf --preview 'ps -o pid,user,etime,cmd -p {1}' | cut -d, -f1)
    [ -n "$pid" ] && kill "$pid"
}

#== Misc
## c: clear the screen
alias c='clear'
## st: systemd units in a TUI
alias st='systemctl-tui'
## replay: start the OBS replay buffer, minimised to tray
alias replay="obs --startreplaybuffer --minimize-to-tray >/dev/null 2>&1 &"
## camera: preview the webcam in mpv, low latency
alias camera="mpv --profile=low-latency --untimed --window-scale=0.60 --ovc=nvenc /dev/video0 >/dev/null 2>&1 &"

#------------------------------------------------------------------------------
# The `?` cheat sheet
#------------------------------------------------------------------------------
# One scanner, two front ends: `?` renders, `??` pipes the same rows into fzf.
# Add ~/.config/shell/local.sh for anything machine-specific; it is scanned too
# and is the right place for work hostnames that should not be in the repo.
_cmd_files() {
    echo "$HOME/.config/shell/common.sh"
    echo "$HOME/.config/shell/local.sh"
    # Only the rc file of the shell you are actually in. Scanning both would
    # list every shared entry twice and show zsh-only commands inside bash.
    if [ -n "${ZSH_VERSION:-}" ]; then
        echo "$HOME/.zshrc"
        for f in "$HOME/.config/zsh/plugins/"*.zsh; do
            [ -r "$f" ] && echo "$f"
        done
    elif [ -n "${BASH_VERSION:-}" ]; then
        echo "$HOME/.bashrc"
    fi
}

# Emits: category <TAB> name <TAB> description
_cmd_scan() {
    _cmd_files | while IFS= read -r f; do
        [ -r "$f" ] || continue
        # Leading whitespace is stripped first: plenty of these comments sit
        # indented inside an `if has <tool>` block.
        awk '
            { line = $0; sub(/^[ \t]+/, "", line) }
            line ~ /^#== / { cat = substr(line, 5); next }
            line ~ /^## / {
                e = substr(line, 4)
                name = e; sub(/:.*/, "", name)
                desc = e; sub(/^[^:]*:[ \t]*/, "", desc)
                printf "%s\t%s\t%s\n", (cat == "" ? "Misc" : cat), name, desc
            }
        ' "$f"
    done
}

#== Help
## ?: cheat sheet of your own commands, by category; ? <filter> narrows it
cheat() {
    # Both shells keep COLUMNS up to date; tput is the fallback for a shell
    # that does not, and 80 for a pipe with no terminal behind it at all.
    _cheat_cols=${COLUMNS:-$(tput cols 2>/dev/null || echo 80)}
    _cheat_rows=${LINES:-$(tput lines 2>/dev/null || echo 24)}
    _cheat_color=0; [ -t 1 ] && _cheat_color=1

    # LC_ALL=C so awk counts bytes predictably; dw() below turns bytes back
    # into display columns, which is what keeps Polish descriptions aligned.
    _cheat_out=$(_cmd_scan | LC_ALL=C awk \
        -v cols="$_cheat_cols" -v color="$_cheat_color" \
        -v filter="$(printf '%s' "${1:-}" | tr '[:upper:]' '[:lower:]')" '
        # dw() is display columns, not bytes: UTF-8 continuation bytes and any
        # colour escapes do not take up space on screen. Getting this wrong is
        # exactly what made the right-hand column wander.
        function dw(s,   t) {
            t = s
            gsub(esc "\\[[0-9;]*m", "", t)      # colour sequences
            gsub(/[\200-\277]/, "", t)          # UTF-8 continuation bytes
            return length(t)
        }
        function pad(s, w,   n) { n = w - dw(s); return n > 0 ? s sprintf("%" n "s", "") : s }
        function cut(s, w,   t) {
            if (dw(s) <= w) return s
            t = substr(s, 1, w - 3)
            sub(/[\300-\377][\200-\277]*$/, "", t)   # never leave half a character
            return t "..."     # ASCII: a pager on a machine with no UTF-8
        }                      # locale would render a real ellipsis as noise
        # The name is padded BEFORE the colour is wrapped around it, and the
        # description is padded on its own. Nothing that carries an escape is
        # ever handed to pad(), so a cell is always exactly nwid + dwid + 3 wide.
        function name_(c, i,   nm) {
            nm = pad(EN[c, i], nwid)
            return color ? esc "[32m" nm esc "[0m" : nm
        }
        function cell(c, i)  { return "  " name_(c, i) " " cut(ED[c, i], dwid) }
        function lcell(c, i) { return "  " name_(c, i) " " pad(cut(ED[c, i], dwid), dwid) }
        BEGIN { FS = "\t"; esc = sprintf("%c", 27) }
        {
            # The category counts as matchable text, so `? git` brings up the
            # whole Git section and not only the lines with "git" in them.
            if (filter != "" && index(tolower($1 " " $2 " " $3), filter) == 0) next
            if (!($1 in ci)) { ci[$1] = ++nc; cname[nc] = $1 }
            c = ci[$1]; k = ++cnt[c]
            EN[c, k] = $2; ED[c, k] = $3
        }
        END {
            if (nc == 0) { print "nothing matches " filter; exit }
            # Two columns only once each half still fits a readable
            # description. Below this the halves cut every line to ~30
            # characters, which is worse than simply scrolling.
            two  = (cols >= 120)
            half = two ? int((cols - 2) / 2) : cols - 1
            for (c = 1; c <= nc; c++) {
                if (c > 1) print ""
                printf "%s\n", color ? esc "[1;34m" cname[c] esc "[0m" : cname[c]
                m = cnt[c]
                # Name column width is per category: one long name in one
                # section must not indent every other section on the sheet.
                nwid = 6
                for (i = 1; i <= m; i++) if (dw(EN[c, i]) + 1 > nwid) nwid = dw(EN[c, i]) + 1
                if (nwid > 18) nwid = 18
                dwid = half - nwid - 3
                if (two) {
                    rows = int((m + 1) / 2)
                    for (r = 1; r <= rows; r++) {
                        # column-major, so each column reads top to bottom
                        if (r + rows <= m) print lcell(c, r) "  " cell(c, r + rows)
                        else print cell(c, r)
                    }
                } else {
                    for (r = 1; r <= m; r++) print cell(c, r)
                }
            }
            print ""
            printf "%s\n", color \
                ? esc "[2m??  pick one interactively    doctor  what is missing" esc "[0m" \
                : "??  pick one interactively    doctor  what is missing"
        }')

    # Page only when it would scroll off the screen, so the common case is
    # instant and the long case is still readable.
    if [ -t 1 ] && [ "$(printf '%s\n' "$_cheat_out" | wc -l)" -gt "$((_cheat_rows - 2))" ]; then
        # -F quits at once if it turns out to fit, -X leaves the text on
        # screen afterwards, which is the point of a cheat sheet.
        printf '%s\n' "$_cheat_out" # | less -RFX
    else
        printf '%s\n' "$_cheat_out"
    fi
}

## ??: pick one of your own commands and put it on the command line
cmds() {
    # `?` needs nothing but awk, so it keeps working here; say so rather than
    # letting the pipeline fail with `command not found`.
    has fzf || { echo "fzf is not installed -- use ? for the plain list" >&2; return 1; }
    _cmd_scan |
        awk -F'\t' '{ printf "%-16s %-20s %s\n", $2, $1, $3 }' |
        sort |
        fzf --header 'your own commands' --no-multi |
        awk '{print $1}'
}

## doctor: list tools this config uses that are missing, and how to install them
doctor() {
    missing=""
    for t in fzf fd rg bat eza zoxide delta git stow tmux nvim tldr jq; do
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

# Anything machine-specific: work hostnames, project paths, tokens. Not in the
# repo, scanned by `?` all the same.
[ -r "$HOME/.config/shell/local.sh" ] && . "$HOME/.config/shell/local.sh"
