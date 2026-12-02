# Bundle commands share manifest selection, parsing and planning.
zb_prepare_bundle() {
    case "$manifest" in /*) ;; *) manifest=./$manifest ;; esac
    zb_init
    zb_parse_manifest "$manifest" "$zb_tmp/requested" 0
    zb_collect "$zb_tmp/state"
    zb_bundle_plan "$zb_tmp/state" "$zb_tmp/requested" "$zb_tmp/plan"
}
zb_bundle_report() {
    zb_section 'Resolved formula aliases:' "$zb_tmp/plan/aliases"
    zb_section 'Missing Brewfile packages:' "$zb_tmp/plan/missing"
    zb_section 'Missing runtime dependencies (parent -> dependency):' "$zb_tmp/plan/missing-deps"
}
