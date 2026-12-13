# Keep verified per-bottle runtime edges outside the replaceable API cache.
# Serialize publishers and revalidate under the lock before repairing a file.
# Readers see either the old file or a complete new file on the same filesystem.
zb_save_snapshots() (
    set -- "$1"/*
    [ -f "$1" ] || exit 0
    mkdir -p "$zb_archive" || exit 1
    staging=$(mktemp -d "$zb_archive/.tmp.XXXXXXXX") || exit 1
    lock=$zb_archive/.publish.lock
    locked=0
    trap 'rm -rf -- "$staging"; if [ "$locked" -eq 1 ]; then rmdir "$lock"; fi' 0
    trap 'exit 129' HUP
    trap 'exit 130' INT
    trap 'exit 143' TERM
    # mkdir is atomic on both macOS and Linux; never steal a possibly live lock.
    tries=0
    until mkdir "$lock" 2>/dev/null; do
        [ -d "$lock" ] && [ ! -L "$lock" ] || exit 1
        tries=$((tries+1))
        [ "$tries" -lt 10 ] || exit 1
        sleep 1
    done
    locked=1
    for file do
        target=$zb_archive/${file##*/}
        candidate=$staging/${file##*/}
        cp "$file" "$candidate" || exit 1
        existing=
        if [ -e "$target" ] || [ -L "$target" ]; then
            [ -f "$target" ] && [ ! -L "$target" ] || exit 1
            existing=$target
        fi
        decision=$(ZB_SNAPSHOT_SOURCE="$candidate" ZB_SNAPSHOT_TARGET="$existing" \
            ZB_SNAPSHOT_KEY="${file##*/}" \
            awk -v snapshot_mode=publish -f "$zb_common/snapshot.awk") || exit 1
        case "$decision" in
            keep) continue ;; # A valid snapshot wins, even if staged edges differ.
            publish) ;;
            *) exit 1 ;;
        esac
        if [ -n "$existing" ]; then
            mv -f "$candidate" "$target" || exit 1
        else
            ln "$candidate" "$target" || exit 1
        fi
    done
)
