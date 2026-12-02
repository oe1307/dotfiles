# Input: installed records and a single consistent formula-index snapshot.
# Output: normalized runtime graph, name map and explicit uncertainty records.
BEGIN {
    FS=OFS="\t"
    atom="[A-Za-z0-9][A-Za-z0-9_.+@-]*"
    core="^" atom "$"
    pkg="^(" atom "|" atom "/" atom "/" atom "|cask:" atom ")$"
}
function normalize(n) {
    sub(/^homebrew\/core\//,"",n)
    sub(/^homebrew\/cask\//,"cask:",n)
    return n
}
function compatible(tag) {
    if(tag=="all") return 1
    if(os=="Linux") return arch=="x86_64" ? tag=="x86_64_linux" : (tag=="arm64_linux" || tag=="aarch64_linux")
    if(tag ~ /_linux$/) return 0
    return arch=="arm64" ? tag ~ /^arm64_/ : tag !~ /^arm64_/
}
function invalid(msg) { print "error: " msg > "/dev/stderr"; failed=1; exit 1 }
FILENAME==ARGV[1] { installed[$1]=$2; hash[$1]=$3; next }
NF!=4 { invalid("malformed formula index row") }
$1=="N" {
    if($2 !~ core || $3 !~ core) invalid("invalid formula/alias name")
    if(($2 in canonical) && canonical[$2]!=$3) invalid("ambiguous alias: " $2)
    canonical[$2]=$3; next
}
$1=="M" {
    if(!($2 in installed) || $2 !~ core || ($2 in metadata)) invalid("invalid formula metadata record")
    version[$2]=$3; metadata[$2]=$4; next
}
$1=="H" {
    if(!($2 in installed) || $2 !~ core) invalid("invalid bottle record")
    if(length($3)==64 && $3 ~ /^[0-9a-fA-F]+$/ && ("h" $3)==("h" hash[$2]) && compatible($4)) matched[$2]=1
    next
}
$1=="E" {
    if(!($2 in installed) || $2 !~ core) invalid("invalid dependency parent")
    dep=normalize($3)
    if(dep !~ pkg) { baddep[$2]=1; next }
    raw[$2 SUBSEP dep]=1; next
}
{ invalid("unknown formula index record") }
END {
    if(failed) exit 1
    for(n in canonical) print n,canonical[n] > (out "/names.raw")
    for(n in installed) {
        reason=""
        if(n ~ /[:\/]/) reason="unsupported cask or tap metadata"
        else if(hash[n] ~ /^source:/) reason="source build"
        else if(!(n in metadata)) reason="metadata missing"
        else if(metadata[n]!="ok" || (n in baddep)) reason="invalid or unsupported dependency metadata"
        else if(("v" version[n])!=("v" installed[n])) reason="version mismatch (installed " installed[n] ", cached " version[n] ")"
        else if(!(n in matched)) reason="bottle SHA-256 mismatch"
        if(reason!="") print n,reason > (out "/unknown.raw")
    }
    for(k in raw) {
        split(k,a,SUBSEP); n=a[1]; dep=a[2]
        if(dep in canonical) dep=canonical[dep]
        print n,dep > (out "/edges.raw")
        if(!(dep in installed)) print n,dep > (out "/missing-deps.raw")
    }
}
