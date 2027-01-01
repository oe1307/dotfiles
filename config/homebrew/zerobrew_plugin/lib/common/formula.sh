# Export aliases, versions, bottle hashes and platform runtime edges in one
# SQLite statement, so a refresh cannot mix metadata from different queries.
# Homebrew uses_from_macos contexts can be strings or nonempty arrays.
# Only runtime contexts contribute edges; reject unknown context types/values.
zb_formula_snapshot() (
    installed=$1
    output=$2
    zb_schema "$zb_cache" 2 || exit 1
    names=$(awk -F '\t' 'BEGIN { sep=""; q=sprintf("%c",39) } $1 !~ /[:\/]/ { printf "%s%s%s%s",sep,q,$1,q; sep="," } END { if(sep=="") printf "NULL" }' "$installed")
    deps="json_extract(body,'$.dependencies')"
    uses="'[]'"
    if [ "$zb_os" = Linux ]; then
        case "$zb_arch" in
        aarch64 | arm64)
            v1=arm64_linux
            v2=aarch64_linux
            ;;
        x86_64)
            v1=x86_64_linux
            v2=x86_64_linux
            ;;
        esac
        deps="CASE WHEN json_type(body,'$.variations.$v1.dependencies')='array' THEN json_extract(body,'$.variations.$v1.dependencies') WHEN json_type(body,'$.variations.$v2.dependencies')='array' THEN json_extract(body,'$.variations.$v2.dependencies') ELSE $deps END"
        uses="CASE WHEN json_type(body,'$.variations.$v1.uses_from_macos')='array' THEN json_extract(body,'$.variations.$v1.uses_from_macos') WHEN json_type(body,'$.variations.$v2.uses_from_macos')='array' THEN json_extract(body,'$.variations.$v2.uses_from_macos') ELSE COALESCE(json_extract(body,'$.uses_from_macos'),'[]') END"
    fi
    zb_sql "$zb_cache" "
WITH chosen AS (
    SELECT name, body, $deps AS deps, $uses AS uses
    FROM formulas WHERE name IN ($names)
)
SELECT 'N', name, name, '' FROM formulas
UNION ALL
SELECT 'N', a.alias, a.name, '' FROM formula_aliases a
JOIN formulas f ON f.name=a.name
WHERE NOT EXISTS (SELECT 1 FROM formulas n WHERE n.name=a.alias)
UNION ALL
SELECT 'M', name,
    COALESCE(json_extract(body,'$.versions.stable'),'') ||
    CASE WHEN COALESCE(json_extract(body,'$.revision'),0)>0 THEN '_' || json_extract(body,'$.revision') ELSE '' END,
    CASE WHEN json_extract(body,'$.name')=name
        AND json_type(body,'$.versions.stable')='text'
        AND COALESCE(json_type(body,'$.revision'),'integer')='integer'
        AND COALESCE(json_extract(body,'$.revision'),0)>=0
        AND json_type(body,'$.dependencies')='array'
        AND json_type(deps)='array' AND json_type(uses)='array'
        AND json_type(body,'$.bottle.stable.files')='object'
        AND NOT EXISTS (SELECT 1 FROM json_each(deps) d WHERE d.type!='text')
        AND NOT EXISTS (
            SELECT 1 FROM json_each(uses) u WHERE CASE u.type
                WHEN 'text' THEN 0
                WHEN 'object' THEN
                    (SELECT COUNT(*) FROM json_each(u.value))!=1 OR EXISTS (
                        SELECT 1 FROM json_each(u.value) c WHERE CASE c.type
                            WHEN 'text' THEN c.value NOT IN ('runtime','build','test')
                            WHEN 'array' THEN json_array_length(c.value)=0 OR EXISTS (
                                SELECT 1 FROM json_each(c.value) t
                                WHERE t.type!='text' OR t.value NOT IN ('runtime','build','test'))
                            ELSE 1 END)
                ELSE 1 END)
        THEN 'ok' ELSE 'invalid metadata' END
FROM chosen
UNION ALL
SELECT 'H', f.name, json_extract(b.value,'$.sha256'), b.key
FROM chosen f, json_each(f.body,'$.bottle.stable.files') b
WHERE b.type='object' AND json_type(b.value,'$.sha256')='text'
UNION ALL
SELECT 'E', f.name, d.value, '' FROM chosen f, json_each(f.deps) d WHERE d.type='text'
UNION ALL
SELECT 'E', f.name, u.value, '' FROM chosen f, json_each(f.uses) u WHERE u.type='text'
UNION ALL
SELECT 'E', f.name, c.key, '' FROM chosen f, json_each(f.uses) u,
    json_each(CASE WHEN u.type='object' THEN u.value ELSE '{}' END) c
WHERE u.type='object' AND CASE c.type
    WHEN 'text' THEN c.value='runtime'
    WHEN 'array' THEN EXISTS (SELECT 1 FROM json_each(c.value) t WHERE t.type='text' AND t.value='runtime')
    ELSE 0 END
ORDER BY 1,2,3,4;" >"$output" || zb_die 'cannot read formula index (try zb update)'
    [ -s "$output" ] || zb_die 'empty formula index (run zb update)'
)
