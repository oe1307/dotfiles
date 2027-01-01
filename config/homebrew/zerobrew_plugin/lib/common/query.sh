# Read-only deps/uses commands. Default: transitive runtime dependencies.
zb_query() {
    direction=$1; shift
    direct=0 tree=0
    while [ "$#" -gt 0 ]; do
        case "$1" in
        --direct)
            direct=1; shift
            ;;
        --tree)
            [ "$direction" = forward ] || zb_die '--tree is only supported for deps'
            tree=1; shift
            ;;
        -h | --help)
            if [ "$direction" = forward ]; then
                printf '%s\n' 'Usage: zb deps [--direct | --tree] FORMULA...'
            else printf '%s\n' 'Usage: zb uses [--direct] FORMULA...'; fi
            printf '%s\n' 'Read the installed runtime graph from cached metadata; unverified results exit 2.'; return 0
            ;;
        --)
            shift; break
            ;;
        -*) zb_die "unknown option: $1" ;;
        *) break ;;
        esac
    done
    [ "$#" -gt 0 ] || zb_die 'specify at least one installed package'
    [ "$direct:$tree" != 1:1 ] || zb_die '--direct conflicts with --tree'
    zb_init
    : >"$zb_tmp/input"
    for name; do
        case "$name" in '' | [!A-Za-z0-9]* | *[!A-Za-z0-9_.+@:/-]*) zb_die "invalid package name: $name" ;; esac
        printf 'brew "%s"\n' "$name" >>"$zb_tmp/input"
    done
    zb_parse_manifest "$zb_tmp/input" "$zb_tmp/requested" 0
    zb_collect "$zb_tmp/state"
    zb_resolve "$zb_tmp/state" "$zb_tmp/requested" "$zb_tmp/query"
    zb_section 'Resolved formula aliases:' "$zb_tmp/query/aliases" >&2
    if [ -s "$zb_tmp/query/missing" ]; then
        zb_section 'Packages not installed:' "$zb_tmp/query/missing" >&2; return 1
    fi
    zb_walk "$zb_tmp/state" "$zb_tmp/query/roots" "$direction" "$direct" "$zb_tmp/result"
    if [ "$tree" -eq 1 ]; then
        awk -F '\t' '
            FILENAME==ARGV[1] { adj[$1,++count[$1]]=$2; next }
            function visit(n,indent,    i,d) {
                print indent n (seen[n] ? " (already shown)" : "")
                if(seen[n]++) return
                for(i=1;i<=count[n];i++) visit(adj[n,i],indent "  ")
            }
            { visit($0,"") }
        ' "$zb_tmp/state/edges" "$zb_tmp/query/roots"
    else
        cut -f1 "$zb_tmp/result"
    fi
    # In reverse queries unknown nodes anywhere could hide a dependent.
    if [ "$direction" = forward ]; then
        cut -f1 "$zb_tmp/result" >"$zb_tmp/result-names"
        cat "$zb_tmp/query/roots" "$zb_tmp/result-names" >"$zb_tmp/reachable.raw"
        sort -u "$zb_tmp/reachable.raw" >"$zb_tmp/reachable"
        awk -F '\t' 'FILENAME==ARGV[1] { r[$0]=1; next } $1 in r' "$zb_tmp/reachable" "$zb_tmp/state/unknown" >"$zb_tmp/unknown"
        awk -F '\t' 'FILENAME==ARGV[1] { r[$0]=1; next } $1 in r' "$zb_tmp/reachable" "$zb_tmp/state/missing-deps" >"$zb_tmp/missing"
    else
        cp "$zb_tmp/state/unknown" "$zb_tmp/unknown"
        cp "$zb_tmp/state/missing-deps" "$zb_tmp/missing"
    fi
    zb_section 'Unverified metadata (results may be incomplete):' "$zb_tmp/unknown" >&2
    zb_section 'Missing runtime dependencies (parent -> dependency):' "$zb_tmp/missing" >&2
    if [ -s "$zb_tmp/unknown" ] || [ -s "$zb_tmp/missing" ]; then return 2; fi
    return 0
}
