# Keep verified per-bottle runtime edges outside the replaceable API cache.
# Publish complete files atomically on the same filesystem; never replace an
# existing snapshot (another zb invocation may have captured it first).
zb_save_snapshots() (
    set -- "$1"/*
    [ -f "$1" ] || exit 0
    mkdir -p "$zb_archive" || exit 1
    staging=$(mktemp -d "$zb_archive/.tmp.XXXXXXXX") || exit 1
    trap 'rm -rf -- "$staging"' 0
    trap 'exit 129' HUP
    trap 'exit 130' INT
    trap 'exit 143' TERM
    for file do
        target=$zb_archive/${file##*/}
        [ ! -e "$target" ] && [ ! -L "$target" ] || continue
        cp "$file" "$staging/${file##*/}" || exit 1
        ln "$staging/${file##*/}" "$target" 2>/dev/null || [ -f "$target" ] || exit 1
    done
)
