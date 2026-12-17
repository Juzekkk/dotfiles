# ~/.zshrc -- interactive zsh.
#
# PATH and exports are in ~/.profile, pulled in by ~/.zprofile.
# Aliases and functions are in ~/.config/shell/common.sh, shared with bash.
# This file is the zsh-only part: history, completion, plugins, keybindings.
#
# LOAD ORDER IS LOAD BEARING and the comments below say why at each step.
# Short version: zinit -> completions on fpath -> compinit -> fzf -> fzf-tab
# -> tools -> prompt -> shared file -> autosuggestions -> syntax highlighting LAST.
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
# where install.sh puts what the distro ships too old (nvim, fzf on Ubuntu).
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
# zinit, the plugin manager
#------------------------------------------------------------------------------
# Clones itself on the first start, and each plugin the first time a line
# below loads it; install.sh does that first start for you. All of it lives in
# ~/.local/share/zinit, outside this repo.
#
#   zinit update --all    update every plugin
#   zinit self-update     update zinit itself
#   zinit times           what each plugin cost at startup
#
# Every plugin loads with `light` (no tracking of what it defines, which is
# the fast path), at the one point in the order below where it has to load.
# `wait lucid` is zinit's turbo mode: the plugin loads right after the first
# prompt is drawn instead of before it, silently, still in the order written.
# Four of the five load that way, so the prompt does not wait for them.
ZINIT_HOME=${XDG_DATA_HOME:-$HOME/.local/share}/zinit/zinit.git
if [[ ! -r $ZINIT_HOME/zinit.zsh ]] && (( $+commands[git] )); then
    print -P '%F{blue}zinit: first start, cloning it%f'
    git clone -q --depth=1 https://github.com/zdharma-continuum/zinit "$ZINIT_HOME"
fi
if [[ -r $ZINIT_HOME/zinit.zsh ]]; then
    source $ZINIT_HOME/zinit.zsh
else
    zinit() { : }   # no git: the shell still works, just without plugins
fi

# Cache the output of tools whose init script never changes, and rebuild only
# when the binary is newer than the cache. Saves a fork per shell each.
# The file is named after the whole command, so changing a flag here takes
# effect at once. Not usable for fnm: its output is per-shell.
_evalcache() {
    local key=${(j:_:)@}
    local f=${XDG_CACHE_HOME:-$HOME/.cache}/zsh/init-${key//[^A-Za-z0-9._-]/_}.zsh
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
# install.sh writes the completions that tools generate (gh, uv, rustup, ...)
# into the first directory; no `eval "$(tool completion zsh)"` at startup.
fpath=(${XDG_DATA_HOME:-$HOME/.local/share}/zsh/site-functions $fpath)
if [[ -d /usr/share/zsh/site-functions ]]; then
    fpath=(/usr/share/zsh/site-functions $fpath)
fi
# zsh-completions is nothing but extra _files. blockf stops it editing fpath
# itself: zinit links its files into its own completions directory, which is
# already on fpath, and relinks them after every update.
zinit ice blockf atpull'zinit creinstall -q .'
zinit light zsh-users/zsh-completions

#------------------------------------------------------------------------------
# 2. compinit, cached
#------------------------------------------------------------------------------
# A full compinit rescans every fpath entry. With -C it trusts the dump, which
# is rebuilt once a day. The `touch` matters: compinit only rewrites the dump
# when the file count or zsh version changed, so without it the age test
# stays stale forever and every shell pays for the full check again.
#
# The age test is a glob qualifier, and globs do not expand inside [[ ]]
# (not without EXTENDED_GLOB, which would turn the ~ in HEAD~1 into a
# pattern). An array assignment does expand them: empty means under a day old.
autoload -Uz compinit
_zcd=${XDG_CACHE_HOME:-$HOME/.cache}/zsh/zcompdump-$ZSH_VERSION
[[ -d ${_zcd:h} ]] || mkdir -p ${_zcd:h}
_zcd_old=( ${_zcd}(N.mh+24) )
if [[ ! -s $_zcd ]] || (( $#_zcd_old )); then
    compinit -d $_zcd && touch $_zcd
    { zcompile $_zcd } &!
else
    compinit -C -d $_zcd
fi
unset _zcd _zcd_old
# Plugins that called compdef before compinit existed: zinit kept the calls.
zinit cdreplay -q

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
# The second key works with or without CTRL; use the plain letter where CTRL
# is taken (CTRL-B is tmux's prefix here).
zinit ice wait lucid src'fzf-git.sh'
zinit light junegunn/fzf-git.sh

#------------------------------------------------------------------------------
# 4. fzf-tab -- after compinit and after fzf, before any widget-wrapping plugin
#------------------------------------------------------------------------------
# It does not do completion itself; it renders what zsh's own completion system
# returns. That is why it works for flags, git refs, kill PIDs and the rest.
zinit ice wait lucid
zinit light Aloxaf/fzf-tab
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
# 6. Prompt: starship, set up in ~/.config/starship.toml
#------------------------------------------------------------------------------
# On a machine without starship a plain git-aware prompt stands in. What
# costs time in either is `git status` in a big repository, which is why the
# git config sets core.untrackedCache.
if (( $+commands[starship] )); then
    # A git command that runs past command_timeout (starship.toml) only
    # leaves that part of the prompt out. Starship also prints a WARN line
    # above the prompt each time; errors still show.
    export STARSHIP_LOG=error
    # --print-full-init: plain `starship init zsh` is, in some versions, a
    # one-liner that runs starship again, which would make the cache pointless.
    _evalcache starship init zsh --print-full-init

    # Transient prompt: when you press Enter, the two lines you typed on
    # shrink to `❯ command`, so scrollback reads as a list of commands.
    # Starship has no setting for it in zsh; this is the usual zle hook.
    # STARSHIP_CMD_STATUS is the last command's status, as starship saw it.
    _prompt_full=$PROMPT _rprompt_full=$RPROMPT
    _prompt_collapse() {
        if (( ${STARSHIP_CMD_STATUS:-0} )); then PROMPT='%F{red}❯%f '; else PROMPT='%F{magenta}❯%f '; fi
        RPROMPT=''
        zle .reset-prompt
    }
    _prompt_restore() { PROMPT=$_prompt_full RPROMPT=$_rprompt_full }
    autoload -Uz add-zle-hook-widget add-zsh-hook
    add-zle-hook-widget line-finish _prompt_collapse
    add-zsh-hook precmd _prompt_restore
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
# Turbo-loaded, autosuggestions has missed the precmd it normally starts from,
# so atload starts it.
ZSH_AUTOSUGGEST_STRATEGY=(history completion)
ZSH_AUTOSUGGEST_MANUAL_REBIND=1   # safe only because this loads after every widget
zinit ice wait lucid atload'_zsh_autosuggest_start'
zinit light zsh-users/zsh-autosuggestions
zinit ice wait lucid
zinit light zsh-users/zsh-syntax-highlighting
