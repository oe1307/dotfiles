# Shared POSIX shell environment. Do not change the caller's working directory.
zb_die() {
    printf 'error: %s\n' "$*" >&2; exit 1
}
zb_native() (
    if [ -n "${ZB_PLUGIN_PREFIX_OVERRIDE-}" ]; then
        set -- --prefix "$ZB_PLUGIN_PREFIX_OVERRIDE" "$@"
    fi
    if [ -n "${ZB_PLUGIN_ROOT_OVERRIDE-}" ]; then
        set -- --root "$ZB_PLUGIN_ROOT_OVERRIDE" "$@"
    fi
    exec "${ZB_PLUGIN_ZB:-zb}" "$@"
)
zb_init() {
    export LC_ALL=C
    command -v sqlite3 >/dev/null 2>&1 || zb_die 'sqlite3 is required (install it using the OS package manager)'
    zb_os=$(uname -s)
    zb_arch=$(uname -m)
    case "$zb_os:$zb_arch" in
    Darwin:arm64 | Darwin:x86_64 | Linux:aarch64 | Linux:arm64 | Linux:x86_64) ;;
    *) zb_die "unsupported platform: $zb_os/$zb_arch" ;;
    esac
    if [ -n "${ZB_PLUGIN_ROOT_OVERRIDE-}" ]; then
        zb_root=$ZB_PLUGIN_ROOT_OVERRIDE
    elif [ "${ZEROBREW_ROOT+x}" = x ]; then
        zb_root=$ZEROBREW_ROOT
    elif [ -e /opt/zerobrew ] || [ "$zb_os" = Darwin ]; then
        zb_root=/opt/zerobrew
    else
        zb_root=${XDG_DATA_HOME-"$HOME/.local/share"}/zerobrew
    fi
    [ -n "$zb_root" ] || zb_die 'empty ZeroBrew root'
    case "$zb_root" in /*) ;; *) zb_root=./$zb_root ;; esac
    zb_db=$zb_root/db/zb.sqlite3
    zb_cache=$zb_root/cache/api-cache.sqlite
    zb_archive=$zb_root/plugin-metadata/v1/$zb_os-$zb_arch
    zb_tab=$(printf '\t')
    umask 077
    zb_tmp=$(mktemp -d "${TMPDIR:-/tmp}/zb-plugin.XXXXXXXX") || zb_die 'cannot create temporary directory'
    trap 'rm -rf -- "$zb_tmp"' 0
    trap 'exit 129' HUP
    trap 'exit 130' INT
    trap 'exit 143' TERM
}
