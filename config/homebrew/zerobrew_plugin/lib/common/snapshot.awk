# Shared ZB1 validation for graph reads and publication under the archive lock.
BEGIN {
    atom="[A-Za-z0-9][A-Za-z0-9_.+@-]*"
    core="^" atom "$"
    pkg="^(" atom "|" atom "/" atom "/" atom "|cask:" atom ")$"
    if(snapshot_mode=="publish") { print snapshot_publish_decision(); exit }
}
function bottle_hash(h) { return length(h)==64 && h ~ /^[0-9a-fA-F]+$/ }
function snapshot_quote(s,    q,i) {
    q="'"
    while((i=index(s,"'"))!=0) {
        q=q substr(s,1,i-1) "'\\''"
        s=substr(s,i+1)
    }
    return q s "'"
}
function snapshot_regular(file,    q) {
    q=snapshot_quote(file)
    return system("test -f " q " && test ! -L " q " && test -r " q)==0
}
# Return dependency count + 1 for a valid file, 0 for invalid contents,
# or -1 for a missing, unreadable or non-regular file. Never trust partial edges.
function snapshot_read(file,n,v,h,deps,    line,f,seen,status,count) {
    if(!snapshot_regular(file)) return -1
    status=(getline line < file)
    if(status!=1) { close(file); return status }
    if(split(line,f,"\t")!=5 || f[1]!="ZB1" || ("n" f[2])!=("n" n) ||
       ("v" f[3])!=("v" v) || ("h" f[4])!=("h" h) || f[5] !~ /^[0-9]+$/) {
        close(file); return 0
    }
    while((status=(getline line < file))>0) {
        if(line !~ pkg || seen[line]++) { close(file); return 0 }
        deps[++count]=line
    }
    close(file)
    if(status<0) return -1
    if(count+0!=f[5]+0) return 0
    return count+1
}
# A decision is printed only after validation; awk errors are not decisions.
function snapshot_publish_decision(    source,target,line,f,deps,existing,status) {
    source=ENVIRON["ZB_SNAPSHOT_SOURCE"]
    target=ENVIRON["ZB_SNAPSHOT_TARGET"]
    if(!snapshot_regular(source)) return "unsafe"
    status=(getline line < source)
    close(source)
    if(status!=1 || split(line,f,"\t")!=5 || f[2] !~ core ||
       f[3]=="" || f[3] ~ /[[:cntrl:]]/ || !bottle_hash(f[4]) ||
       f[2] "-" f[4]!=ENVIRON["ZB_SNAPSHOT_KEY"]) return "unsafe"
    if(snapshot_read(source,f[2],f[3],f[4],deps)<=0) return "unsafe"
    if(target=="") return "publish"
    status=snapshot_read(target,f[2],f[3],f[4],existing)
    return status>0 ? "keep" : (status==0 ? "publish" : "unsafe")
}
