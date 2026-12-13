#!/bin/sh
# ~/.config/shell/cheat.sh
#
# `?` — print your own aliases and functions, grouped by the section comments
# they live under in the rc file.
#
# It parses the rc file rather than asking the shell, because only the file
# knows which category a thing belongs to. It then asks the shell which names
# are actually defined right now, so anything guarded by `have` and currently
# inactive is shown greyed out instead of silently promising something that
# will not run.
#
# Why `?` is an alias and not a function: `?` is a glob character, and in zsh
# filename generation beats function lookup, so a function named `?` is never
# reached ("no matches found: ?", or it expands to a one-character filename in
# the current directory). Alias expansion is lexical and happens first, so an
# alias gets through. Defined at the bottom of this file.
#
#   ?         everything
#   ? gpu     only entries whose name, body or section matches "gpu"

cheat() {
    _cheat_rc="${CHEAT_RC:-$HOME/.zshrc}"
    [ -n "${BASH_VERSION:-}" ] && _cheat_rc="${CHEAT_RC:-$HOME/.bashrc}"

    if [ ! -r "$_cheat_rc" ]; then
        printf 'cheat: cannot read %s\n' "$_cheat_rc" >&2
        return 1
    fi

    # Names that exist in this shell right now, one per line. Used to grey out
    # entries whose tool is missing (e.g. `vim` when nvim is not installed).
    _cheat_defined=$(
        if [ -n "${ZSH_VERSION:-}" ]; then
            print -l -- "${(@k)aliases}" "${(@k)functions}" 2>/dev/null
        elif [ -n "${BASH_VERSION:-}" ]; then
            compgen -a 2>/dev/null
            compgen -A function 2>/dev/null
        fi
    )

    _cheat_cols="${COLUMNS:-0}"
    [ "$_cheat_cols" -lt 40 ] 2>/dev/null && _cheat_cols=100

    printf '%s\n' "$_cheat_defined" | awk \
        -v filter="${1:-}" \
        -v cols="$_cheat_cols" \
        -v home="$HOME" \
        -v rcfile="$_cheat_rc" '
    # ---- phase 1: names defined in the live shell -------------------------
    FNR == NR { if ($0 != "") defined[$0] = 1; next }

    # ---- phase 2: parse the rc file ---------------------------------------
    # A section title is a "# Title" line sandwiched between TWO rule lines.
    # Both rules are required. Checking only the one above would make the
    # first line of any prose comment under a banner look like a new section,
    # because the closing rule of the banner itself arms the check again.
    /^#--+$/ {
        # A closing rule confirms the title, and a title is not a description,
        # so drop whatever the line contributed to the comment buffer.
        if (state == 2 && pending != "") { section = pending; cmt = "" }
        pending = ""
        state = 1
        next
    }
    state == 1 && /^#/ {
        t = $0
        sub(/^#[ \t]*/, "", t)
        gsub(/^-+[ \t]*/, "", t)        # their "# --- GPU ---" style
        gsub(/[ \t]*-+$/, "", t)
        pending = t
        # Keep it as a candidate description too. A comment sitting directly
        # under a banner is only a title if a closing rule follows; otherwise
        # it describes the definition below it, and without this it would be
        # swallowed here and lost.
        if (t != "") cmt = (cmt == "" ? t : cmt " " t)
        state = 2
        next
    }
    # A comment block directly above a definition describes it. Contiguous
    # only: a blank line or any code between the two breaks the link, so a
    # stray comment further up never attaches to the wrong thing.
    /^[ \t]*#/ {
        c = $0
        sub(/^[ \t]*#[ \t]*/, "", c)
        if (c != "") cmt = (cmt == "" ? c : cmt " " c)
        state = 0
        next
    }
    /^[ \t]*$/ { cmt = ""; state = 0; next }

    { state = 0; pending = "" }

    # alias name=body, optionally guarded by `have tool &&`
    /^[ \t]*(have [A-Za-z0-9_.-]+ && )?alias [A-Za-z0-9_?.-]+=/ {
        line = $0
        sub(/^[ \t]*/, "", line)
        sub(/^have [A-Za-z0-9_.-]+ && /, "", line)
        sub(/^alias /, "", line)
        eq = index(line, "=")
        name = substr(line, 1, eq - 1)
        body = substr(line, eq + 1)
        gsub(/^['"'"'"]|['"'"'"][ \t]*$/, "", body)
        # Body wins over a comment above for an alias: the body is short,
        # concrete and true, while the comment above tends to explain the
        # guard rather than the command.
        add(name, body)
        cmt = ""
        next
    }

    # function definitions: name() {
    /^[A-Za-z_][A-Za-z0-9_]*\(\)[ \t]*\{/ {
        fname = $0
        sub(/\(\).*$/, "", fname)
        if (fname ~ /^_/) { cmt = ""; next }   # internal helper
        # A function has no one-line body to show, so the comment above is
        # the best description there is. Usage: inside the body is the
        # fallback, handled below.
        add(fname, cmt)
        curfn = fname
        cmt = ""
        next
    }

    # Pick up a "Usage: ..." line inside a function as its description.
    curfn != "" && /Usage:/ {
        u = $0
        sub(/^.*Usage: */, "", u)
        gsub(/["'"'"'][ \t]*$/, "", u)
        if (desc[curfn] == "") desc[curfn] = u
    }
    /^}/ { curfn = ""; cmt = "" }
    { cmt = "" }                      # any other code line breaks the link

    function add(n, b,   i) {
        # Plumbing, not something you would ever type. `deps` stays: it is a
        # real command. `cheat` stays out because `?` already announces it.
        if (n == "have" || n == "cheat" || n == "deps_note" || n == "deps_report") return
        if (n in seen) return
        seen[n] = 1
        order[++count] = n
        sect[n] = (section == "" ? "Other" : section)
        desc[n] = b
        if (!(sect[n] in sectseen)) { sectseen[sect[n]] = 1; sectorder[++nsect] = sect[n] }
    }

    END {
        bold = "\033[1m"; dim = "\033[2m"; name_c = "\033[36m"; off = "\033[0m"
        width = 16
        shown = 0

        for (s = 1; s <= nsect; s++) {
            cursect = sectorder[s]
            header_printed = 0
            for (i = 1; i <= count; i++) {
                n = order[i]
                if (sect[n] != cursect) continue

                hay = n " " desc[n] " " cursect
                if (filter != "" && index(tolower(hay), tolower(filter)) == 0) continue

                if (!header_printed) {
                    printf "\n%s%s%s\n", bold, cursect, off
                    header_printed = 1
                }

                d = desc[n]
                if (d == "") d = "function"
                room = cols - width - 6
                if (room < 20) room = 20
                if (length(d) > room) d = substr(d, 1, room - 1) "…"

                if (n in defined) {
                    printf "  %s%-*s%s %s%s%s\n", name_c, width, n, off, dim, d, off
                } else {
                    printf "  %s%-*s%s %s%s  (inactive)%s\n", dim, width, n, off, dim, d, off
                }
                shown++
            }
        }

        if (shown == 0) {
            if (filter != "") printf "\nNothing matching \"%s\" in %s\n\n", filter, rcfile
            else printf "\nNo aliases or functions found in %s\n\n", rcfile
        } else {
            short = rcfile
            if (home != "" && index(short, home) == 1) short = "~" substr(short, length(home) + 1)
            printf "\n%s%d entries from %s   ? <text> to filter%s\n\n", dim, shown, short, off
        }
    }
    ' - "$_cheat_rc"

    unset _cheat_rc _cheat_defined _cheat_cols
}

# `?` must be an alias; see the note at the top of this file.
alias '?'='cheat'
