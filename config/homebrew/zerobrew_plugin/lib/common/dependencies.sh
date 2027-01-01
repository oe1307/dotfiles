# Shared graph and query helpers. Files contain sorted, tab-delimited records.
zb_collect() (
    dir=$1
    mkdir -p "$dir/snapshots" || exit 1
    zb_installed "$dir/records" || exit 1
    cut -f1 "$dir/records" >"$dir/installed" || exit 1
    zb_formula_snapshot "$dir/records" "$dir/metadata" || exit 1
    for file in names unknown edges missing-deps saved; do : >"$dir/$file.raw"; done
    ZB_SNAPSHOT_ARCHIVE="$zb_archive" ZB_SNAPSHOT_STAGING="$dir/snapshots" \
        awk -v os="$zb_os" -v arch="$zb_arch" -v out="$dir" -f "$zb_common/snapshot.awk" -f "$zb_common/graph.awk" "$dir/records" "$dir/metadata" || exit 1
    for file in names unknown edges missing-deps saved; do
        sort -u "$dir/$file.raw" >"$dir/$file" || exit 1
        rm -f "$dir/$file.raw"
    done
    zb_save_snapshots "$dir/snapshots" || printf '%s\n' 'warning: could not save verified dependency metadata' >&2
)
# Resolve names with exact installed names taking precedence, as in v2.
# Missing roots are kept in the query so check/cleanup can report them.
zb_resolve() (
    dir=$1
    requested=$2
    dest=$3
    mkdir -p "$dest" || exit 1
    : >"$dest/aliases"
    : >"$dest/missing"
    awk -F '\t' -v out="$dest" '
        FILENAME==ARGV[1] { installed[$1]=1; next }
        FILENAME==ARGV[2] { names[$1]=$2; next }
        { n=$0; if(!(n in installed) && n in names) n=names[n]
          if(n!=$0) print $0 " -> " n > (out "/aliases")
          if(!(n in installed)) print n > (out "/missing")
          print n }
    ' "$dir/installed" "$dir/names" "$requested" >"$dest/roots.raw" || exit 1
    sort -u "$dest/roots.raw" >"$dest/roots" || exit 1
    rm -f "$dest/roots.raw"
)
# Breadth-first closure. The first predecessor explains each retained node.
zb_walk() (
    dir=$1
    roots=$2
    direction=$3
    direct=$4
    output=$5
    awk -F '\t' -v reverse="$direction" -v direct="$direct" '
        FILENAME==ARGV[1] { a=$1; b=$2; if(reverse=="reverse") { a=$2; b=$1 }; adj[a,++count[a]]=b; next }
        { if(!seen[$0]++) { queue[++tail]=$0; root[$0]=1 } }
        END {
            initial=tail
            for(head=1;head<=tail;head++) {
                n=queue[head]; if(direct && head>initial) break
                for(i=1;i<=count[n];i++) {
                    d=adj[n,i]; if(!seen[d]++) { queue[++tail]=d; print d "\t" n }
                }
            }
        }
    ' "$dir/edges" "$roots" >"$output.raw" || exit 1
    sort -u "$output.raw" >"$output" || exit 1
    rm -f "$output.raw"
)
zb_bundle_plan() (
    dir=$1
    requested=$2
    plan=$3
    zb_resolve "$dir" "$requested" "$plan" || exit 1
    zb_walk "$dir" "$plan/roots" forward 0 "$plan/required" || exit 1
    cut -f1 "$plan/required" >"$plan/required-names" || exit 1
    cat "$plan/roots" "$plan/required-names" >"$plan/keep.raw" || exit 1
    sort -u "$plan/keep.raw" >"$plan/keep" || exit 1
    rm -f "$plan/keep.raw"
    comm -23 "$dir/installed" "$plan/keep" >"$plan/candidates" || exit 1
    # Unknown metadata and missing deps in the reachable subgraph affect check.
    awk -F '\t' 'FILENAME==ARGV[1] { keep[$0]=1; next } $1 in keep' "$plan/keep" "$dir/unknown" >"$plan/unknown" || exit 1
    awk -F '\t' 'FILENAME==ARGV[1] { keep[$0]=1; next } $1 in keep' "$plan/keep" "$dir/missing-deps" >"$plan/missing-deps" || exit 1
)
zb_section() {
    if [ -s "$2" ]; then
        printf '%s\n' "$1"
        sed 's/^/  /' "$2"
    fi
}
# Topological removal order: dependents before their dependencies. Refuse cycles.
zb_removal_order() (
    dir=$1
    candidates=$2
    awk -F '\t' '
        FILENAME==ARGV[1] { candidate[$0]=1; nodes[++n]=$0; next }
        ($1 in candidate) && ($2 in candidate) { adj[$1,++count[$1]]=$2; indegree[$2]++ }
        END {
            for(k=1;k<=n;k++) {
                found=""
                for(i=1;i<=n;i++) if(!done[nodes[i]] && indegree[nodes[i]]==0) { found=nodes[i]; break }
                if(found=="") exit 1
                print found; done[found]=1
                for(i=1;i<=count[found];i++) indegree[adj[found,i]]--
            }
        }
    ' "$candidates" "$dir/edges"
)
