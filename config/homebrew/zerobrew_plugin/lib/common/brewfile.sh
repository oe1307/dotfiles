# Strict, non-executable subset of the Brewfile DSL.
# Parse a deliberately small, non-executable subset of the Brewfile DSL.
# Unknown syntax, Ruby code, and options are rejected instead of ignored.
# The native dump emits brew "cask:foo" for installed casks.
zb_parse_manifest() (
    input=$1
    output=$2
    empty_ok=$3
    [ -f "$input" ] && [ -r "$input" ] || zb_die "cannot read manifest: $input"
    if ! awk -v empty_ok="$empty_ok" '
        BEGIN {
            atom = "[A-Za-z0-9][A-Za-z0-9_.+@-]*"
            plain = "^(" atom "|" atom "/" atom "/" atom ")$"
            cask = "^cask:" atom "$"
            tap = "^" atom "/" atom "$"
            sq = sprintf("%c", 39)
        }
        function fail(message) {
            printf "error: %s:%d: %s\n", FILENAME, FNR, message > "/dev/stderr"
            failed = 1
            exit 1
        }
        function trim(s) {
            sub(/^[[:space:]]+/, "", s)
            sub(/[[:space:]]+$/, "", s)
            return s
        }
        function normalize(s) {
            if (s ~ /^homebrew\/core\//) sub(/^homebrew\/core\//, "", s)
            else if (s ~ /^homebrew\/cask\//) sub(/^homebrew\/cask\//, "cask:", s)
            return s
        }
        {
            line = trim($0)
            if (line == "" || line ~ /^#/) next
            kind = ""
            if (line ~ /^(brew|cask|tap)[[:space:]]+/) {
                kind = line
                sub(/[[:space:]].*$/, "", kind)
                rest = trim(substr(line, length(kind) + 1))
                quote = substr(rest, 1, 1)
                if (quote != "\"" && quote != sq) fail("expected a quoted package or tap name")
                rest = substr(rest, 2)
                end = index(rest, quote)
                if (!end) fail("unterminated quoted name")
                name = substr(rest, 1, end - 1)
                tail = trim(substr(rest, end + 1))
                if (tail != "" && tail !~ /^#/) fail("unsupported Brewfile options or Ruby syntax")
                if (kind == "tap") {
                    if (name !~ tap) fail("invalid tap name")
                    next
                }
                if (kind == "cask") {
                    sub(/^homebrew\/cask\//, "", name)
                    if (name !~ ("^" atom "$")) fail("invalid cask name")
                    name = "cask:" name
                }
            } else {
                name = line
                sub(/#.*/, "", name)
                name = trim(name)
                if (name == "brew" || name == "cask" || name == "tap") fail("incomplete directive")
            }
            # Validate before normalization too, to reject malformed qualified names.
            if (name !~ plain && name !~ cask) fail("invalid package name or unsupported Brewfile syntax")
            name = normalize(name)
            if (name !~ plain && name !~ cask) fail("invalid normalized package name")
            print name
            count++
        }
        END {
            if (failed) exit 1
            if (!count && !empty_ok) {
                print "error: empty keep list; refusing cleanup" > "/dev/stderr"
                exit 1
            }
        }
    ' "$input" >"$zb_tmp/parsed"; then
        zb_die "manifest parsing failed: $input"
    fi
    sort -u "$zb_tmp/parsed" >"$output" || zb_die 'cannot sort package list'
)
