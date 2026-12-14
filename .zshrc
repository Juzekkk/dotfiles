# ~/.zshrc -- interactive zsh.
#
# PATH and exports are in ~/.profile, pulled in by ~/.zprofile.
# Aliases and functions are in ~/.config/shell/common.sh, shared with bash.
# This file is the zsh-only part: history, completion, plugins, keybindings.
#
# LOAD ORDER IS LOAD BEARING and the comments below say why at each step.
# Short version: completions on fpath -> compinit -> fzf -> fzf-tab -> tools
# -> prompt -> shared file -> autosuggestions -> syntax highlighting LAST.
#
# Measure a change:  hyperfine -N -w 3 -r 30 'zsh -i -c exit'
# Find a slow line:  put `zmodload zsh/zprof` at the top and `zprof` at the end

[[ -o interactive ]] || return

#------------------------------------------------------------------------------
# PATH, re-asserted
#------------------------------------------------------------------------------
# PATH itself is built in ~/.profile. But zsh reads /etc/zshrc AFTER
# ~/.zprofile, so a distro file, a nix profile or a conda hook can still push
# itself in front of what .profile set. ~/.local/bin has to stay first: it is
# where install.sh puts a current fzf and the bat/fd symlinks on Ubuntu.
# `typeset -U` keeps path free of duplicates; path and PATH are the same thing.
typeset -U path PATH
[[ -d $HOME/.local/bin ]] && path=($HOME/.local/bin $path)

#------------------------------------------------------------------------------
# History
#------------------------------------------------------------------------------
HISTFILE=${XDG_STATE_HOME:-$HOME/.local/state}/zsh/history
[[ -d ${HISTFILE:h} ]] || mkdir -p ${HISTFILE:h}
HISTSIZE=100000
SAVEHIST=100000
setopt EXTENDED_HISTORY SHARE_HISTORY HIST_IGNORE_ALL_DUPS HIST_IGNORE_SPACE
setopt HIST_REDUCE_BLANKS HIST_VERIFY
setopt AUTO_CD AUTO_PUSHD PUSHD_IGNORE_DUPS INTERACTIVE_COMMENTS

#------------------------------------------------------------------------------
# Plugin loading, without a plugin manager
#------------------------------------------------------------------------------
# Five plugins do not need zinit. Benchmarks put a hand-written loader level
# with antidote and ahead of zinit, and the real startup cost is forks from
# `eval "$(tool init)"` and an uncached compinit, not the manager.
#
# _plug prefers the distro package and clones only what is not packaged.
# The distro paths differ and that difference silently breaks many configs:
# Arch installs to /usr/share/zsh/plugins/<name>/, Debian and Ubuntu to
# /usr/share/<name>/.
ZPLUG=${XDG_DATA_HOME:-$HOME/.local/share}/zsh/plugins

_plug() {
    local name=${1:t} d f
    for d in /usr/share/zsh/plugins/$name /usr/share/$name $ZPLUG/$name; do
        [[ -d $d ]] && break
    done
    if [[ ! -d $d ]]; then
        (( $+commands[git] )) || return 1
        d=$ZPLUG/$name
        git clone -q --depth=1 "https://github.com/$1" "$d" || return 1
    fi
    for f in $d/$name.plugin.zsh $d/$name.zsh; do
        [[ -r $f ]] && { source $f; return 0 }
    done
    return 1
}

# Cache the output of tools whose init script never changes, and rebuild only
# when the binary is newer than the cache. Saves a fork per shell each.
# Not usable for fnm: its output is per-shell.
_evalcache() {
    local f=${XDG_CACHE_HOME:-$HOME/.cache}/zsh/init-${1:t}.zsh
    local bin=${commands[$1]:A}
    [[ -n $bin ]] || return 1
    if [[ ! -s $f || $bin -nt $f ]]; then
        [[ -d ${f:h} ]] || mkdir -p ${f:h}
        "$@" >| $f 2>/dev/null
        zcompile $f 2>/dev/null
    fi
    source $f
}

#------------------------------------------------------------------------------
# 1. Completions on fpath -- must happen BEFORE compinit
#------------------------------------------------------------------------------
fpath=(${XDG_DATA_HOME:-$HOME/.local/share}/zsh/site-functions $fpath)
if [[ -d /usr/share/zsh/site-functions ]]; then
    fpath=(/usr/share/zsh/site-functions $fpath)
fi
# zsh-completions ships extra _files; it is sourced for its src/ directory only.
if [[ -d $ZPLUG/zsh-completions/src ]]; then
    fpath=($ZPLUG/zsh-completions/src $fpath)
elif (( $+commands[git] )) && [[ ! -d $ZPLUG/zsh-completions ]]; then
    git clone -q --depth=1 https://github.com/zsh-users/zsh-completions $ZPLUG/zsh-completions 2>/dev/null \
        && fpath=($ZPLUG/zsh-completions/src $fpath)
fi

#------------------------------------------------------------------------------
# 2. compinit, cached
#------------------------------------------------------------------------------
# A full compinit rescans every fpath entry. With -C it trusts the dump.
# The `touch` matters: compinit only rewrites the dump when the file count or
# zsh version changed, so without it the mtime test stays stale forever and
# every shell pays for the full check again.
autoload -Uz compinit
_zcd=${XDG_CACHE_HOME:-$HOME/.cache}/zsh/zcompdump-$ZSH_VERSION
[[ -d ${_zcd:h} ]] || mkdir -p ${_zcd:h}
if [[ ! -s $_zcd || -n ${_zcd}(#qN.mh+24) ]]; then
    compinit -d $_zcd && touch $_zcd
    { zcompile $_zcd } &!
else
    compinit -C -d $_zcd
fi
unset _zcd

zstyle ':completion:*' menu no                         # fzf-tab owns the menu
zstyle ':completion:*' matcher-list 'm:{a-zA-Z}={A-Za-z}'
zstyle ':completion:*:descriptions' format '[%d]'      # fzf-tab needs this for group headers
zstyle ':completion:*' list-colors ${(s.:.)LS_COLORS}
zstyle ':completion:*:git-checkout:*' sort false

#------------------------------------------------------------------------------
# 3. fzf -- before fzf-tab, because both bind Tab and fzf-tab must bind it last
#------------------------------------------------------------------------------
# `fzf --zsh` only exists from fzf 0.48. Ubuntu 24.04 ships 0.44.1, where the
# flag is an error, so fall back to the script files apt installs. `doctor`
# and install.sh handle getting a current fzf onto such a machine.
if (( $+commands[fzf] )); then
    autoload -Uz is-at-least
    if is-at-least 0.48.0 ${${(s: :)"$(fzf --version)"}[1]}; then
        source <(fzf --zsh)
    else
        for f in /usr/share/doc/fzf/examples/key-bindings.zsh \
                 /usr/share/doc/fzf/examples/completion.zsh; do
            [[ -r $f ]] && source $f
        done
        unset f
    fi
fi

# fzf-git.sh: CTRL-G then f/b/t/r/h/s/l/w for files, branches, tags, remotes,
# hashes, stashes, reflogs, worktrees. CTRL-G ? lists them.
# The second key works with or without CTRL; use the plain letter if CTRL-B is
# your tmux prefix.
[[ -r ${XDG_DATA_HOME:-$HOME/.local/share}/fzf-git.sh/fzf-git.sh ]] &&
    source ${XDG_DATA_HOME:-$HOME/.local/share}/fzf-git.sh/fzf-git.sh

#------------------------------------------------------------------------------
# 4. fzf-tab -- after compinit and after fzf, before any widget-wrapping plugin
#------------------------------------------------------------------------------
# It does not do completion itself; it renders what zsh's own completion system
# returns. That is why it works for flags, git refs, kill PIDs and the rest.
if _plug Aloxaf/fzf-tab; then
    zstyle ':fzf-tab:*' use-fzf-default-opts yes   # off by default, so opt in
    zstyle ':fzf-tab:*' switch-group '<' '>'
    zstyle ':fzf-tab:complete:cd:*' fzf-preview \
        'eza -1 --color=always $realpath 2>/dev/null || ls -1 $realpath'
    zstyle ':fzf-tab:complete:__zoxide_z:*' fzf-preview \
        'eza -1 --color=always $realpath 2>/dev/null || ls -1 $realpath'
    zstyle ':fzf-tab:complete:(kill|ps):argument-rest' fzf-preview \
        'ps -o pid,user,%cpu,%mem,cmd -p $word'
    zstyle ':fzf-tab:complete:systemctl-*:*' fzf-preview \
        'SYSTEMD_COLORS=1 systemctl status $word'
fi

#------------------------------------------------------------------------------
# 5. Tools
#------------------------------------------------------------------------------
(( $+commands[zoxide] )) && _evalcache zoxide init --cmd cd zsh
(( $+commands[fnm] ))    && eval "$(fnm env --use-on-cd --shell zsh)"

# command-not-found: use whatever the distro ships rather than an OMZ snippet.
for f in /usr/share/doc/pkgfile/command-not-found.zsh /etc/zsh_command_not_found; do
    [[ -r $f ]] && { source $f; break }
done
unset f

#------------------------------------------------------------------------------
# 6. Prompt
#------------------------------------------------------------------------------
# Three steps down, so a bare machine still gets a git-aware prompt.
# Starship and oh-my-posh render within a couple of milliseconds of each other;
# what actually costs time is `git status` in a big repo, which is why
# install.sh sets core.untrackedCache.
if (( $+commands[oh-my-posh] )) && [[ -r $HOME/.config/ohmyposh/zen.toml ]]; then
    _evalcache oh-my-posh init zsh --config $HOME/.config/ohmyposh/zen.toml
elif (( $+commands[starship] )); then
    _evalcache starship init zsh
else
    autoload -Uz vcs_info add-zsh-hook
    zstyle ':vcs_info:git:*' formats ' %F{magenta}%b%f'
    add-zsh-hook precmd vcs_info
    setopt PROMPT_SUBST
    PROMPT='%F{blue}%~%f${vcs_info_msg_0_} %(?.%F{green}.%F{red})❯%f '
fi

#------------------------------------------------------------------------------
# 7. Shared aliases and functions
#------------------------------------------------------------------------------
[[ -r $HOME/.config/shell/common.sh ]] && source $HOME/.config/shell/common.sh

# ffmpeg_compress is zsh-only (it uses zsh arrays), so it stays its own file
# and is left exactly as you wrote it -- the `##` line below registers it in
# the `?` picker without touching the plugin.
#== Media
## ffmpeg_compress: compress a video to a target size with ffmpeg
[[ -r $HOME/.config/zsh/plugins/ffmpeg_compress.plugin.zsh ]] &&
    source $HOME/.config/zsh/plugins/ffmpeg_compress.plugin.zsh

#------------------------------------------------------------------------------
# 8. Keybindings and discoverability
#------------------------------------------------------------------------------
bindkey -e
bindkey '^p' history-search-backward
bindkey '^n' history-search-forward
bindkey '^[w' kill-region
bindkey '^[[1;5D' backward-word      # Ctrl+Left
bindkey '^[[1;5C' forward-word       # Ctrl+Right
bindkey '^H' backward-kill-word      # Ctrl+Backspace

# Esc Esc puts sudo in front of the current (or last) command.
# Five lines instead of the Oh-My-Zsh sudo plugin.
_sudo-cmd() {
    [[ -z $BUFFER ]] && zle up-history
    [[ $BUFFER != sudo\ * ]] && BUFFER="sudo $BUFFER"
    zle end-of-line
}
zle -N _sudo-cmd
bindkey '\e\e' _sudo-cmd

# `?` and `??` have to be aliases, not functions: both are glob patterns, and
# filename generation beats function lookup in zsh, so a function named `?` is
# never reached. Alias expansion happens earlier than either.
# ? and ?? are registered in common.sh, which both shells share.
alias '?'=cheat
alias '??'=_cmd-pick

# print -z pushes the choice onto the next prompt, so you can edit before running.
_cmd-pick() {
    local c
    c=$(cmds) || return
    [[ -n $c ]] && print -z "$c "
}

# Ctrl-X ? does the same from inside the line editor.
_cmd-widget() {
    local c
    c=$(cmds)
    [[ -n $c ]] && LBUFFER+="$c "
    zle reset-prompt
}
zle -N _cmd-widget
bindkey '^X?' _cmd-widget

# run-help is aliased to `man` by default, so it fails on builtins and your own
# functions. Unalias it and Alt-h on a half-typed command opens the right page.
#== Help
## help: documentation for the command you are typing (also Alt-h)
autoload -Uz run-help run-help-git run-help-ip run-help-sudo
(( ${+aliases[run-help]} )) && unalias run-help
alias help=run-help

#------------------------------------------------------------------------------
# 9. Autosuggestions, then syntax highlighting LAST
#------------------------------------------------------------------------------
# Both wrap every ZLE widget, so anything that defines widgets must already
# have run. Syntax highlighting goes last of all, per its own INSTALL.md.
ZSH_AUTOSUGGEST_STRATEGY=(history completion)
ZSH_AUTOSUGGEST_MANUAL_REBIND=1   # safe only because this loads after every widget
_plug zsh-users/zsh-autosuggestions
_plug zsh-users/zsh-syntax-highlighting
