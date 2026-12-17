# ~/.bashrc -- interactive bash.
#
# bash is the fallback shell here: the machine that has no zsh, the SSH session
# that drops you in sh, a rescue console. So this file stays small and does the
# same things as ~/.zshrc minus the zsh-only parts.
#
# PATH and exports are in ~/.profile.
# Aliases and functions are in ~/.config/shell/common.sh, shared with zsh.

# shellcheck disable=SC1090  # every `source` here is a path found at runtime
# shellcheck disable=SC2034  # __git_ps1 reads GIT_PS1_* out of the environment

# Not interactive? Do nothing. Scp and rsync break on any output from here.
case $- in *i*) ;; *) return ;; esac

# Login bash reads .profile, a plain interactive bash (a new terminal tab, a
# tmux pane) does not -- so pull it in here when it has not run yet. .profile
# sets DOTFILES_PROFILE_LOADED before it sources this file back, which is what
# keeps the two from sourcing each other forever.
if [ -z "${DOTFILES_PROFILE_LOADED:-}" ] && [ -r "$HOME/.profile" ]; then
    . "$HOME/.profile"
fi

#------------------------------------------------------------------------------
# History
#------------------------------------------------------------------------------
HISTFILE="${XDG_STATE_HOME:-$HOME/.local/state}/bash/history"
[ -d "${HISTFILE%/*}" ] || mkdir -p "${HISTFILE%/*}"
HISTSIZE=100000
HISTFILESIZE=100000
HISTCONTROL=ignoreboth:erasedups   # no dups, no lines starting with a space
HISTTIMEFORMAT='%F %T '
shopt -s histappend cmdhist        # append instead of overwrite; one-line multiline cmds
shopt -s cdspell dirspell          # forgive small typos in directory names
# Write each command to the file as it runs, not only when the terminal closes.
# zsh gets this from SHARE_HISTORY; in bash it takes a PROMPT_COMMAND entry,
# appended rather than assigned so it survives alongside a prompt tool's own.
case "${PROMPT_COMMAND:-}" in
    *"history -a"*) ;;
    *) PROMPT_COMMAND="history -a${PROMPT_COMMAND:+; $PROMPT_COMMAND}" ;;
esac
shopt -s checkwinsize              # keep $LINES/$COLUMNS right after a resize
shopt -s globstar 2>/dev/null      # **/ recursion
shopt -s autocd 2>/dev/null        # `..` instead of `cd ..`

#------------------------------------------------------------------------------
# Completion
#------------------------------------------------------------------------------
for f in /usr/share/bash-completion/bash_completion /etc/bash_completion; do
    [ -r "$f" ] && { . "$f"; break; }
done
unset f
# Your own completions, same directory the installer writes to.
if [ -d "${XDG_DATA_HOME:-$HOME/.local/share}/bash-completion/completions" ]; then
    for f in "${XDG_DATA_HOME:-$HOME/.local/share}"/bash-completion/completions/*; do
        [ -r "$f" ] && . "$f"
    done
    unset f
fi

bind 'set completion-ignore-case on'
bind 'set show-all-if-ambiguous on'
bind '"\e[A": history-search-backward'   # Up filters by what you typed
bind '"\e[B": history-search-forward'

#------------------------------------------------------------------------------
# fzf
#------------------------------------------------------------------------------
# `fzf --bash` only exists from fzf 0.48; Ubuntu 24.04 ships 0.44.1, where the
# flag is a hard error. Fall back to the scripts the distro package installs.
if command -v fzf >/dev/null 2>&1; then
    if fzf --bash </dev/null >/dev/null 2>&1; then
        eval "$(fzf --bash)"
    else
        for f in /usr/share/doc/fzf/examples/key-bindings.bash \
                 /usr/share/bash-completion/completions/fzf; do
            [ -r "$f" ] && . "$f"
        done
        unset f
    fi
fi

#------------------------------------------------------------------------------
# Shared aliases and functions
#------------------------------------------------------------------------------
[ -r "$HOME/.config/shell/common.sh" ] && . "$HOME/.config/shell/common.sh"

# ? and ?? are registered in common.sh, which both shells share.
alias '?'=cheat
alias '??'=_cmd_pick

# bash has no `print -z`, so the picker pushes the choice into history instead:
# pick it, then press Up to edit and run it.
_cmd_pick() {
    local c
    c=$(cmds) || return
    [ -n "$c" ] || return
    history -s "$c"
    printf '%s\n' "$c"
}

# Ctrl-X ? inserts the choice straight onto the line.
_cmd_insert() {
    local c
    c=$(cmds) || return
    [ -n "$c" ] && READLINE_LINE="${READLINE_LINE}${c} "
    READLINE_POINT=${#READLINE_LINE}
}
bind -x '"\C-x?": _cmd_insert' 2>/dev/null

#------------------------------------------------------------------------------
# Tools
#------------------------------------------------------------------------------
# No eval cache here: bash runs seldom enough that two forks do not matter.
command -v zoxide >/dev/null 2>&1 && eval "$(zoxide init --cmd cd bash)"
command -v fnm    >/dev/null 2>&1 && eval "$(fnm env --use-on-cd --shell bash)"

#------------------------------------------------------------------------------
# Prompt
#------------------------------------------------------------------------------
# starship, from the same ~/.config/starship.toml as zsh, so both shells look
# alike. Without it, a plain git-aware prompt.
if command -v starship >/dev/null 2>&1; then
    # A git command that runs past command_timeout (starship.toml) only
    # leaves that part of the prompt out. Starship also prints a WARN line
    # above the prompt each time; errors still show.
    export STARSHIP_LOG=error
    eval "$(starship init bash)"
else
    # __git_ps1 comes with bash-completion's git-prompt; skip the branch if not.
    if ! command -v __git_ps1 >/dev/null 2>&1; then
        for f in /usr/share/git/completion/git-prompt.sh \
                 /usr/lib/git-core/git-sh-prompt; do
            [ -r "$f" ] && { . "$f"; break; }
        done
        unset f
    fi
    if command -v __git_ps1 >/dev/null 2>&1; then
        GIT_PS1_SHOWDIRTYSTATE=1
        PS1='\[\e[34m\]\w\[\e[35m\]$(__git_ps1 " %s")\[\e[0m\] \$ '
    else
        PS1='\[\e[34m\]\w\[\e[0m\] \$ '
    fi
fi
