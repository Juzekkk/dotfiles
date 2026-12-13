#!/bin/sh
# ~/.config/shell/deps.sh
#
# Optional-dependency registry, shared by .zshrc and .bashrc.
#
# The point: nothing in a shell config should ever abort because a tool is not
# installed. Every optional integration gets guarded with `have`, which both
# checks for the command AND records it when missing, so one call does the
# work of two:
#
#     have fzf && eval "$(fzf --zsh)"
#
# At the end of startup `deps_report` prints a single line naming what is
# missing. `deps` prints the full table with an install command for each,
# picked for whatever package manager this machine actually has.
#
# POSIX sh on purpose: zsh and bash both source this file unchanged.
# Note that zsh does not word-split unquoted parameters, so the lists below
# are newline-separated and read back with `while read`, never `for x in $var`.

_DEPS_MISSING=""   # newline separated, for the table
_DEPS_INLINE=""    # space separated, used for dedup
_DEPS_SHORT=""     # first few only, for the one-line summary
_DEPS_COUNT=0
_DEPS_SHORT_MAX=6  # beyond this the summary says "+N more"

#------------------------------------------------------------------------------
# Package manager detection, once per shell
#------------------------------------------------------------------------------
_DEPS_PM=none
for _pm in pacman apt dnf zypper brew; do
    if command -v "$_pm" >/dev/null 2>&1; then
        _DEPS_PM="$_pm"
        break
    fi
done
unset _pm

# Turn a package name into this machine's install command.
_deps_pkg() {
    case "$_DEPS_PM" in
        pacman) echo "sudo pacman -S $1" ;;
        apt)    echo "sudo apt install $1" ;;
        dnf)    echo "sudo dnf install $1" ;;
        zypper) echo "sudo zypper install $1" ;;
        brew)   echo "brew install $1" ;;
        *)      echo "install '$1' with your package manager" ;;
    esac
}

#------------------------------------------------------------------------------
# How to install each thing
#------------------------------------------------------------------------------
# Keep this list in step with what the configs actually use. A command with no
# entry here still gets reported, just without a hint.
_deps_how() {
    case "$1" in
        # --- shell ---
        git)        _deps_pkg git ;;
        fzf)        _deps_pkg fzf ;;
        zoxide)     _deps_pkg zoxide ;;
        starship)   _deps_pkg starship ;;
        oh-my-posh) echo "curl -s https://ohmyposh.dev/install.sh | bash -s" ;;
        fnm)        echo "curl -fsSL https://fnm.vercel.app/install | bash" ;;
        juliaup)    echo "curl -fsSL https://install.julialang.org | sh" ;;
        uv)         echo "curl -LsSf https://astral.sh/uv/install.sh | sh" ;;

        # --- neovim: editor and pickers ---
        nvim)       _deps_pkg neovim ;;
        rg)         _deps_pkg ripgrep ;;
        lazygit)    _deps_pkg lazygit ;;
        tree-sitter) echo "cargo install tree-sitter-cli   # not the npm build" ;;

        # --- neovim: language servers and tools ---
        lua-language-server)    _deps_pkg lua-language-server ;;
        basedpyright-langserver) echo "uv tool install basedpyright" ;;
        ruff)                   echo "uv tool install ruff" ;;
        stylua)                 echo "cargo install stylua" ;;
        rust-analyzer)          echo "rustup component add rust-analyzer" ;;
        codelldb)               echo "https://github.com/vadimcn/codelldb/releases -> put on PATH" ;;

        # --- not packages ---
        zinit) echo "rm -rf \"\$ZINIT_HOME\" and restart the shell (needs git)" ;;
        *.plugin.zsh) echo "expected in this dotfiles repo under ~/.config/zsh/plugins/" ;;

        *) echo "no install hint; see your dotfiles" ;;
    esac
}

#------------------------------------------------------------------------------
# have <command>  ->  true if present; records it when not
#------------------------------------------------------------------------------
have() {
    if command -v "$1" >/dev/null 2>&1; then
        return 0
    fi
    # Do not record the same command twice if it is guarded in several places.
    case " $_DEPS_INLINE " in
        *" $1 "*) return 1 ;;
    esac
    _deps_record "$1"
    return 1
}

# Shared by have and deps_note.
_deps_record() {
    _DEPS_MISSING="${_DEPS_MISSING}$1
"
    _DEPS_INLINE="${_DEPS_INLINE}$1 "
    _DEPS_COUNT=$((_DEPS_COUNT + 1))
    if [ "$_DEPS_COUNT" -le "$_DEPS_SHORT_MAX" ]; then
        _DEPS_SHORT="${_DEPS_SHORT}$1 "
    fi
}

# Record something as missing without it being a command on PATH, e.g. a file.
deps_note() {
    case " $_DEPS_INLINE " in
        *" $1 "*) return 0 ;;
    esac
    _deps_record "$1"
}

#------------------------------------------------------------------------------
# Reporting
#------------------------------------------------------------------------------
# One line at startup. Set DEPS_QUIET=1 before sourcing to suppress it.
deps_report() {
    [ "$_DEPS_COUNT" -eq 0 ] && return 0
    [ -n "${DEPS_QUIET:-}" ] && return 0
    _more=""
    if [ "$_DEPS_COUNT" -gt "$_DEPS_SHORT_MAX" ]; then
        _more="+$((_DEPS_COUNT - _DEPS_SHORT_MAX)) more "
    fi
    printf '\033[33mmissing (%d):\033[0m %s%s\033[2m— `deps` for install commands\033[0m\n' \
        "$_DEPS_COUNT" "$_DEPS_SHORT" "$_more"
    unset _more
}

# The full table, on demand.
deps() {
    if [ "$_DEPS_COUNT" -eq 0 ]; then
        printf 'Everything this shell config uses is installed.\n'
        return 0
    fi
    printf '\n\033[1mMissing (%d)\033[0m   package manager: %s\n\n' "$_DEPS_COUNT" "$_DEPS_PM"
    printf '%s' "$_DEPS_MISSING" | while IFS= read -r _c; do
        [ -n "$_c" ] || continue
        printf '  \033[33m%-28s\033[0m %s\n' "$_c" "$(_deps_how "$_c")"
    done
    printf '\nNothing here is required; the shell works without all of it.\n\n'
}
