#!/bin/sh

repo="$HOME/dotfiles"

link_config() {
    if [ -L "$2" ] && [ "$(readlink "$2")" = "$1" ]; then
        return 0
    fi
    if [ -e "$2" ] && [ ! -L "$2" ] && [ ! -f "$2" ]; then
        printf 'Skipping non-regular destination: %s\n' "$2" >&2
        return 1
    fi
    ln -snvi "$1" "$2"
}

# Merge existing directories so local files survive migration from copies.
install_config() (
    src=$1 dst=$2 mode=$3
    if [ -L "$src" ] || [ ! -e "$src" ]; then
        printf 'Missing or unexpected source: %s\n' "$src" >&2
        exit 1
    fi

    # Keep the config root and Flatpak shim parents as real directories.
    case "$src" in
        "$repo/config"|"$repo/config/homebrew"|"$repo/config/homebrew/zerobrew_shims") merge=yes ;;
        *) merge=no ;;
    esac
    if [ "$mode" = link ] && [ "$merge" = no ]; then
        if [ ! -d "$src" ] || [ ! -d "$dst" ] || [ -L "$dst" ]; then
            link_config "$src" "$dst"
            exit $?
        fi
    fi
    if [ -L "$dst" ]; then
        printf 'Skipping existing symbolic link: %s\n' "$dst" >&2
        exit 1
    fi
    if [ ! -d "$src" ]; then
        [ ! -e "$dst" ] || [ -f "$dst" ] || exit 1
        cp -i "$src" "$dst"
        exit $?
    fi

    mkdir -p "$dst" || exit 1
    failed=0
    for entry in "$src"/* "$src"/.[!.]* "$src"/..?*; do
        [ -e "$entry" ] || continue
        install_config "$entry" "$dst/${entry##*/}" "$mode" || failed=1
    done
    if [ "$mode" = link ] && [ -x /usr/bin/flatpak ] &&
        [ "$src" = "$repo/config/homebrew/zerobrew_shims" ]; then
        link_config "$repo/bin/flatpak" "$dst/flatpak" || failed=1
    fi
    exit "$failed"
)

# Windows applications need native files on the Windows filesystem.
copy_windows_config() (
    win_home=$(powershell.exe -NoLogo -NoProfile -NonInteractive -Command '[Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false); [Console]::WriteLine($HOME)') || exit 1
    win_home=$(printf '%s' "$win_home" | tr -d '\r')
    [ -n "$win_home" ] || exit 1
    win_home=$(wslpath -u "$win_home") || exit 1
    case "$win_home" in
        /*) [ -d "$win_home" ] || exit 1 ;;
        *) exit 1 ;;
    esac
    install_config "$repo/config" "$win_home/.config" copy
)

ensure_nvram() (
    key=$1
    value=$2

    if current=$(nvram "$key" 2>/dev/null) &&
        [ "$current" = "$(printf '%s\t%s' "$key" "$value")" ]; then
        printf 'Skipping already configured NVRAM: %s=%s\n' "$key" "$value"
        exit 0
    fi

    sudo nvram "$key=$value"
)

enable_podman_agent() (
    label=local.dotfiles.podman
    src="$repo/launchd/$label.plist"
    dst="$HOME/Library/LaunchAgents/$label.plist"
    domain="gui/$(id -u)"

    plutil -lint "$src" || exit 1
    mkdir -p "${dst%/*}" || exit 1
    if [ -L "$dst" ] || { [ -e "$dst" ] && [ ! -f "$dst" ]; }; then
        printf 'Skipping unexpected LaunchAgent destination: %s\n' "$dst" >&2
        exit 1
    fi

    if ! cmp -s "$src" "$dst"; then
        cp -i "$src" "$dst" && cmp -s "$src" "$dst" || exit 1
        if launchctl print "$domain/$label" >/dev/null 2>&1; then
            launchctl bootout "$domain/$label" || exit 1
        fi
    elif launchctl print "$domain/$label" >/dev/null 2>&1; then
        exit 0
    fi
    launchctl bootstrap "$domain" "$dst"
)

configure_google_dns() (
    services=$(networksetup -listnetworkserviceorder) || exit 1

    targets=$(printf '%s\n' "$services" | awk '
        /^\([0-9]+\) / { sub(/^\([0-9]+\) /, ""); name = $0; next }
        /^\(\*\) / { name = ""; next }
        /^\(Hardware Port: (Wi-Fi,|[^,]*Ethernet|[^,]*LAN)/ && name != "" { print name }
        /^\(Hardware Port: / { name = "" }
    ')

    if [ -z "$targets" ]; then
        printf 'No Wi-Fi or Ethernet services found\n' >&2
        exit 1
    fi

    failed=0
    while IFS= read -r service; do
        if ! current=$(networksetup -getdnsservers "$service"); then
            printf 'Cannot read DNS servers: %s\n' "$service" >&2
            failed=1
            continue
        fi
        if [ "$current" = "$(printf '8.8.8.8\n8.8.4.4')" ] ||
            [ "$current" = "$(printf '8.8.4.4\n8.8.8.8')" ]; then
            printf 'Skipping already configured Google DNS: %s\n' "$service"
            continue
        fi
        printf 'Configuring Google DNS: %s\n' "$service"
        sudo networksetup -setdnsservers "$service" \
            8.8.8.8 8.8.4.4 || failed=1
    done <<EOF
$targets
EOF

    exit "$failed"
)

required_failures=0
optional_failures=0
failures=

run_step() {
    step_kind=$1
    shift
    "$@" && return 0
    step_status=$?
    failures="${failures}
  $step_kind (exit $step_status): $*"
    case "$step_kind" in
    ERROR) required_failures=$((required_failures + 1)) ;;
    WARNING) optional_failures=$((optional_failures + 1)) ;;
    esac
    return 0
}

# dotfiles
for name in zshrc bashrc profile hushlogin; do
    run_step ERROR install_config "$repo/shell/$name" "$HOME/.$name" link
done
run_step ERROR install_config "$repo/config" "$HOME/.config" link

os=$(uname) || exit 1
if [ "$os" = "Darwin" ]; then
    clangd="$HOME/Library/Preferences/clangd"
    run_step WARNING mkdir -p "$clangd"
    run_step WARNING install_config "$repo/config/clangd/config.yaml" "$clangd/config.yaml" link
    run_step WARNING chmod -R go-w /opt/homebrew/share
    preference() { run_step WARNING defaults write "$@"; }
    for storage in Network Local USB; do
        preference com.apple.desktopservices "DSDontWrite${storage}Stores" true
    done
    preference -g com.apple.trackpad.scaling -int 3
    preference -g com.apple.sound.beep.volume -float 0.0
    preference com.apple.screencapture location -string "$HOME/Downloads"
    preference com.apple.screencapture type -string "png"
    preference NSGlobalDomain AppleShowAllExtensions -bool true
    preference com.apple.finder ShowPathbar -bool true
    preference com.apple.finder _FXSortFoldersFirst -bool true
    preference -g KeyRepeat -int 2
    preference -g InitialKeyRepeat -int 15
    preference com.apple.dock tilesize -int 16
    preference com.apple.dock autohide -bool true
    preference com.apple.screencapture show-thumbnail -bool false
    preference com.apple.AppleMultitouchTrackpad FirstClickThreshold -int 0
    preference com.apple.AppleMultitouchTrackpad SecondClickThreshold -int 0
    preference com.apple.AppleMultitouchTrackpad Clicking -bool true
    preference com.apple.driver.AppleBluetoothMultitouch.trackpad Clicking -bool true
    run_step WARNING defaults -currentHost write -g com.apple.mouse.tapBehavior -int 1
    preference com.microsoft.Powerpoint NSUserKeyEquivalents -dict-add "数式" "^e"
    preference -g AppleEnableSwipeNavigateWithScrolls -bool false
    preference com.apple.AppleMultitouchTrackpad ForceSuppressed -bool true
    preference com.apple.dock orientation -string left
    run_step WARNING configure_google_dns
    run_step WARNING ensure_nvram BootPreference %00
    run_step WARNING brew autoupdate delete
    run_step WARNING brew autoupdate start 12h --upgrade --cleanup --immediate --sudo
    run_step WARNING link_config "$HOME/Library/CloudStorage/Box-Box/" "$HOME/Box"
    run_step WARNING link_config "/opt/zerobrew/bin/podman" "/opt/zerobrew/bin/docker"
    run_step WARNING enable_podman_agent
elif [ "$os" = "Linux" ]; then
    if [ -n "${WSL_DISTRO_NAME:-}" ] || grep -qi microsoft /proc/sys/kernel/osrelease 2>/dev/null; then
        run_step ERROR copy_windows_config
    fi
    if [ -x /usr/bin/flatpak ]; then
        run_step ERROR "$repo/bin/flatpak" remote-add --user --if-not-exists \
            flathub https://dl.flathub.org/repo/flathub.flatpakrepo
        run_step ERROR "$repo/bin/flatpak" remote-add --user --if-not-exists \
            flatpark https://dl.flatpark.org/flatpark.flatpakrepo
    fi
    enable_brew_autoupdate() {
        systemctl --user daemon-reload && systemctl --user enable --now brew-autoupdate.timer
    }
    run_step WARNING enable_brew_autoupdate
    run_step WARNING link_config "$HOME/.local/share/zerobrew/prefix/bin/podman" "$HOME/.local/share/zerobrew/prefix/bin/docker"
fi

if [ "$required_failures" -ne 0 ] || [ "$optional_failures" -ne 0 ]; then
    printf 'Setup summary: %s required failure(s), %s optional failure(s)\n%s\n' \
        "$required_failures" "$optional_failures" "$failures" >&2
fi
[ "$required_failures" -eq 0 ]
