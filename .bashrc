#
# ~/.bashrc
#

# If not running interactively, don't do anything
[[ $- != *i* ]] && return

alias ls='ls -a --color=auto'
alias grep='grep --color=auto'
PS1='[\u@\h \W]\$ '
. "$HOME/.cargo/env"

. "$HOME/.local/bin/env"

# >>> juliaup initialize >>>

# !! Contents within this block are managed by juliaup !!

case ":$PATH:" in
    *:/home/juzek/.juliaup/bin:*)
        ;;

    *)
        export PATH=/home/juzek/.juliaup/bin${PATH:+:${PATH}}
        ;;
esac
# Tab completion for juliaup and julia channel selection
[ -f "/home/juzek/.julia/juliaup/completions/bash.sh" ] && source "/home/juzek/.julia/juliaup/completions/bash.sh"

# <<< juliaup initialize <<<
