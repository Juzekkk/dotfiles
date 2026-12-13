#
# ~/.bashrc
#

# If not running interactively, don't do anything
[[ $- != *i* ]] && return

#------------------------------------------------------------------------------
# PATH
#------------------------------------------------------------------------------
# Replaces `. "$HOME/.cargo/env"` and `. "$HOME/.local/bin/env"`. Those files
# are written by the rustup and uv installers, they are not part of these
# dotfiles, and all they did was exactly this. On a machine where the installer
# never ran, sourcing them fails and ~/.local/bin never reaches PATH.
_prepend_path() {
    [ -n "$1" ] || return
    case ":$PATH:" in
        *":$1:"*) ;;
        *) PATH="$1:$PATH" ;;
    esac
}
_prepend_path "$HOME/.juliaup/bin"
_prepend_path "$HOME/.opencode/bin"
_prepend_path "$HOME/.cargo/bin"
_prepend_path "$HOME/.local/bin"
export PATH

#------------------------------------------------------------------------------
# Optional dependencies
#------------------------------------------------------------------------------
if [ -r "$HOME/.config/shell/deps.sh" ]; then
    . "$HOME/.config/shell/deps.sh"
else
    have() { command -v "$1" >/dev/null 2>&1; }
    deps_report() { :; }
fi

#------------------------------------------------------------------------------
# Aliases
#------------------------------------------------------------------------------
alias ls='ls -a --color=auto'
alias grep='grep --color=auto'
have nvim && alias vim='nvim'

#------------------------------------------------------------------------------
# Prompt
#------------------------------------------------------------------------------
if have oh-my-posh && [ -r "$HOME/.config/ohmyposh/zen.toml" ]; then
    eval "$(oh-my-posh init bash --config "$HOME/.config/ohmyposh/zen.toml")"
elif have starship; then
    eval "$(starship init bash)"
else
    PS1='[\u@\h \W]\$ '
fi

#------------------------------------------------------------------------------
# juliaup
#------------------------------------------------------------------------------
# PATH is handled above; this only adds completion.
[ -r "$HOME/.julia/juliaup/completions/bash.sh" ] && \
    . "$HOME/.julia/juliaup/completions/bash.sh"

#------------------------------------------------------------------------------
# Shell integrations
#------------------------------------------------------------------------------
have fzf    && eval "$(fzf --bash)"
have zoxide && eval "$(zoxide init --cmd cd bash)"

deps_report
