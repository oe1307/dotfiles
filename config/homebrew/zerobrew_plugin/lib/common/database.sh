# Read-only access to the supported ZeroBrew schemas (install v1, API v2).
zb_sql() (
    db=$1; shift
    [ -f "$db" ] && [ -r "$db" ] || zb_die "database not readable: $db (run zb update for metadata)"
    exec sqlite3 -init /dev/null -batch -bail -readonly -noheader -list -separator "$zb_tab" "$db" "$@"
)
zb_schema() (
    version=$(zb_sql "$1" 'PRAGMA user_version;') || exit 1
    [ "$version" = "$2" ] || zb_die "unsupported schema version $version in $1 (expected $2)"
)
zb_installed() (
    zb_schema "$zb_db" 1 || exit 1
    zb_sql "$zb_db" 'SELECT name, version, store_key, installed_at FROM installed_kegs ORDER BY name;' >"$1" || exit 1
    # Restrict identifiers before using them in SQL or passing them to zb.
    awk -F '\t' '
        BEGIN { atom="[A-Za-z0-9][A-Za-z0-9_.+@-]*"; name="^(" atom "|" atom "/" atom "/" atom "|cask:" atom ")$" }
        NF!=4 || $1 !~ name || $2=="" || $3=="" || $4 !~ /^[0-9]+$/ || $2 ~ /[[:cntrl:]]/ || $3 ~ /[[:cntrl:]]/ { exit 1 }
    ' "$1" || zb_die 'invalid installed package record'
)
