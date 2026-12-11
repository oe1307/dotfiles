# Input: installed records and a single consistent formula-index snapshot.
# Output: normalized runtime graph, name map and explicit uncertainty records.
BEGIN {
    FS=OFS="\t"
    archive=ENVIRON["ZB_SNAPSHOT_ARCHIVE"]
    staging=ENVIRON["ZB_SNAPSHOT_STAGING"]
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
function bottle_hash(h) { return length(h)==64 && h ~ /^[0-9a-fA-F]+$/ }
function invalid(msg) { print "error: " msg > "/dev/stderr"; failed=1; exit 1 }
function edge(n,d) {
    print n,d > (out "/edges.raw")
    if(!(d in installed)) print n,d > (out "/missing-deps.raw")
}
# Saved edges were already normalized against the aliases at capture time.
# Do not reinterpret them using a newer alias map. Check the entire file before
# trusting any edge; a truncated or mismatched snapshot is not verification.
function saved(n,    file,line,f,deps,seen,status,count,i) {
    if(archive=="" || n !~ core || !bottle_hash(hash[n])) return 0
    file=archive "/" n "-" hash[n]
    if((getline line < file)!=1) { close(file); return 0 }
    if(split(line,f,FS)!=5 || f[1]!="ZB1" || f[2]!=n ||
       ("v" f[3])!=("v" installed[n]) || ("h" f[4])!=("h" hash[n]) || f[5] !~ /^[0-9]+$/) {
        close(file); return 0
    }
    while((status=(getline line < file))>0) {
        if(line !~ pkg || seen[line]++) { close(file); return 0 }
        deps[++count]=line
    }
    close(file)
    if(status!=0 || count+0!=f[5]+0) return 0
    for(i=1;i<=count;i++) edge(n,deps[i])
    return 1
}
function stage(n,    file,i) {
    if(staging=="") return
    file=staging "/" n "-" hash[n]
    print "ZB1",n,installed[n],hash[n],depcount[n]+0 > file
    for(i=1;i<=depcount[n];i++) print deps_by_parent[n,i] > file
    close(file)
}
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
    if(bottle_hash($3) && ("h" $3)==("h" hash[$2]) && compatible($4)) matched[$2]=1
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
    for(k in raw) {
        split(k,a,SUBSEP); n=a[1]; dep=a[2]
        if(dep in canonical) dep=canonical[dep]
        if(!normalized[n,dep]++) deps_by_parent[n,++depcount[n]]=dep
    }
    for(n in installed) {
        reason=""
        if(n ~ /[:\/]/) reason="unsupported cask or tap metadata"
        else if(hash[n] ~ /^source:/) reason="source build"
        else if(!(n in metadata)) reason="metadata missing"
        else if(metadata[n]!="ok" || (n in baddep)) reason="invalid or unsupported dependency metadata"
        else if(("v" version[n])!=("v" installed[n])) reason="version mismatch (installed " installed[n] ", cached " version[n] ")"
        else if(!(n in matched)) reason="bottle SHA-256 mismatch"
        if(saved(n)) {
            if(reason!="") print n,reason > (out "/saved.raw")
            continue
        }
        if(reason!="") print n,reason > (out "/unknown.raw")
        else stage(n)
        for(i=1;i<=depcount[n];i++) edge(n,deps_by_parent[n,i])
    }
}
