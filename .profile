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

# <<< juliaup initialize <<<
