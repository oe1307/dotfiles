#!/bin/sh

copy_config() (
    src=$1
    dst=$2

    if [ ! -e "$src" ] && [ ! -L "$src" ]; then
        printf 'Missing source: %s\n' "$src" >&2
        exit 1
    elif [ -L "$dst" ]; then
        printf 'Skipping existing symbolic link: %s\n' "$dst" >&2
    elif [ -L "$src" ]; then
        printf 'Skipping source symbolic link: %s\n' "$src" >&2
    elif [ -d "$src" ]; then
        mkdir -p "$dst" || {
            printf 'Cannot create directory: %s\n' "$dst" >&2; exit 1
        }
        failed=0
        for entry in "$src"/* "$src"/.[!.]* "$src"/..?*; do
            [ -e "$entry" ] || [ -L "$entry" ] || continue
            copy_config "$entry" "$dst/${entry##*/}" || failed=1
        done
        exit "$failed"
    elif [ -e "$dst" ] && [ ! -f "$dst" ]; then
        printf 'Skipping non-regular destination: %s\n' "$dst" >&2
    else
        cp -i "$src" "$dst" || {
            printf 'Cannot copy: %s -> %s\n' "$src" "$dst" >&2; exit 1
        }
    fi
)

copy_windows_config() (
    if ! windows_home=$(powershell.exe -NoLogo -NoProfile -NonInteractive -Command '[Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false); [Console]::WriteLine($HOME)'); then
        printf 'Cannot determine PowerShell HOME\n' >&2
        exit 1
    fi
    windows_home=$(printf '%s' "$windows_home" | tr -d '\r')
    if [ -z "$windows_home" ] || ! windows_home=$(wslpath -u "$windows_home"); then
        printf 'Cannot convert PowerShell HOME to a WSL path\n' >&2
        exit 1
    fi
    case "$windows_home" in
    /*) ;;
    *)
        printf 'Invalid PowerShell HOME path: %s\n' "$windows_home" >&2; exit 1
        ;;
    esac
    if [ ! -d "$windows_home" ]; then
        printf 'PowerShell HOME is not accessible: %s\n' "$windows_home" >&2
        exit 1
    fi
    copy_config "$HOME/dotfiles/config" "$windows_home/.config"
)

link_config() {
    if [ -d "$2" ] && [ ! -L "$2" ]; then
        printf 'Skipping existing directory: %s\n' "$2" >&2
    else
        ln -snvi "$1" "$2"
    fi
}

link_clangd_config() (
    src="$HOME/.config/clangd/config.yaml"
    dst="$HOME/Library/Preferences/clangd/config.yaml"

    if [ ! -f "$src" ]; then
        printf 'Missing clangd configuration: %s\n' "$src" >&2
        exit 1
    fi
    mkdir -p "${dst%/*}" || exit 1
    if [ -L "$dst" ] && [ "$(readlink "$dst")" = "$src" ]; then
        exit 0
    elif [ -e "$dst" ] || [ -L "$dst" ]; then
        printf 'Skipping existing clangd configuration: %s\n' "$dst" >&2
        exit 1
    fi
    ln -snv "$src" "$dst"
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

enable_brew_autoupdate() {
    if ! command -v systemctl >/dev/null 2>&1; then
        printf 'systemctl not found; skipping Homebrew autoupdate\n' >&2
        return 1
    fi
    systemctl --user daemon-reload &&
        systemctl --user enable --now brew-autoupdate.timer
}

enable_podman_agent() (
    label=local.dotfiles.podman
    src="$HOME/dotfiles/launchd/$label.plist"
    dst="$HOME/Library/LaunchAgents/$label.plist"
    domain="gui/$(id -u)"

    plutil -lint "$src" || exit 1
    mkdir -p "${dst%/*}" || exit 1
    if [ -L "$dst" ] || { [ -e "$dst" ] && [ ! -f "$dst" ]; }; then
        printf 'Skipping unexpected LaunchAgent destination: %s\n' "$dst" >&2
        exit 1
    fi

    if ! cmp -s "$src" "$dst"; then
        copy_config "$src" "$dst" && cmp -s "$src" "$dst" || exit 1
        if launchctl print "$domain/$label" >/dev/null 2>&1; then
            launchctl bootout "$domain/$label" || exit 1
        fi
    elif launchctl print "$domain/$label" >/dev/null 2>&1; then
        exit 0
    fi
    launchctl bootstrap "$domain" "$dst"
)

configure_google_dns() (
    if ! services=$(networksetup -listnetworkserviceorder); then
        exit 1
    fi

    targets=$(printf '%s\n' "$services" | awk '
        /^\([0-9]+\) / {
            name = $0
            sub(/^\([0-9]+\) /, "", name)
            next
        }
        /^\(\*\) / {
            name = ""
            next
        }
        /^\(Hardware Port: / {
            if (name != "" && $0 ~ /Hardware Port: (Wi-Fi,|[^,]*Ethernet|[^,]*LAN)/)
                print name
            name = ""
        }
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
    if "$@"; then
        return 0
    else
        step_status=$?
    fi
    failures="${failures}
  $step_kind (exit $step_status): $*"
    case "$step_kind" in
    ERROR) required_failures=$((required_failures + 1)) ;;
    WARNING) optional_failures=$((optional_failures + 1)) ;;
    esac
    return 0
}

# dotfiles
run_step ERROR copy_config "$HOME/dotfiles/shell/zshrc" "$HOME/.zshrc"
run_step ERROR copy_config "$HOME/dotfiles/shell/bashrc" "$HOME/.bashrc"
run_step ERROR copy_config "$HOME/dotfiles/shell/profile" "$HOME/.profile"
run_step ERROR copy_config "$HOME/dotfiles/shell/hushlogin" "$HOME/.hushlogin"
run_step ERROR copy_config "$HOME/dotfiles/config" "$HOME/.config"

# macOS settings
if os=$(uname); then
    :
else
    printf 'ERROR: Cannot determine operating system\n' >&2
    exit 1
fi
if [ "$os" = "Darwin" ]; then
    run_step WARNING link_clangd_config
    run_step WARNING chmod -R go-w /opt/homebrew/share
    run_step WARNING defaults write com.apple.desktopservices DSDontWriteNetworkStores true
    run_step WARNING defaults write com.apple.desktopservices DSDontWriteLocalStores true
    run_step WARNING defaults write com.apple.desktopservices DSDontWriteUSBStores true
    run_step WARNING defaults write -g com.apple.trackpad.scaling -int 3
    run_step WARNING defaults write -g com.apple.sound.beep.volume -float 0.0
    run_step WARNING defaults write com.apple.screencapture location -string "$HOME/Downloads"
    run_step WARNING defaults write com.apple.screencapture type -string "png"
    run_step WARNING defaults write NSGlobalDomain AppleShowAllExtensions -bool true
    run_step WARNING defaults write com.apple.finder ShowPathbar -bool true
    run_step WARNING defaults write com.apple.finder _FXSortFoldersFirst -bool true
    run_step WARNING defaults write -g KeyRepeat -int 2
    run_step WARNING defaults write -g InitialKeyRepeat -int 15
    run_step WARNING defaults write com.apple.dock tilesize -int 16
    run_step WARNING defaults write com.apple.dock autohide -bool true
    run_step WARNING defaults write com.apple.screencapture show-thumbnail -bool false
    run_step WARNING defaults write com.apple.AppleMultitouchTrackpad FirstClickThreshold -int 0
    run_step WARNING defaults write com.apple.AppleMultitouchTrackpad SecondClickThreshold -int 0
    run_step WARNING defaults write com.apple.AppleMultitouchTrackpad Clicking -bool true
    run_step WARNING defaults write com.apple.driver.AppleBluetoothMultitouch.trackpad Clicking -bool true
    run_step WARNING defaults -currentHost write -g com.apple.mouse.tapBehavior -int 1
    run_step WARNING defaults write com.microsoft.Powerpoint NSUserKeyEquivalents -dict-add "数式" "^e"
    run_step WARNING defaults write -g AppleEnableSwipeNavigateWithScrolls -bool false
    run_step WARNING defaults write com.apple.AppleMultitouchTrackpad ForceSuppressed -bool true
    run_step WARNING defaults write com.apple.dock orientation -string left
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
        run_step ERROR copy_config "$HOME/dotfiles/bin/flatpak" "$HOME/.config/homebrew/zerobrew_shims/flatpak"
        run_step ERROR "$HOME/dotfiles/bin/flatpak" remote-add --user --if-not-exists \
            flathub https://dl.flathub.org/repo/flathub.flatpakrepo
        run_step ERROR "$HOME/dotfiles/bin/flatpak" remote-add --user --if-not-exists \
            flatpark https://dl.flatpark.org/flatpark.flatpakrepo
    fi
    run_step WARNING enable_brew_autoupdate
    run_step WARNING link_config "$HOME/.local/share/zerobrew/prefix/bin/podman" "$HOME/.local/share/zerobrew/prefix/bin/docker"
fi

if [ "$required_failures" -ne 0 ] || [ "$optional_failures" -ne 0 ]; then
    printf 'Setup summary: %s required failure(s), %s optional failure(s)\n%s\n' \
        "$required_failures" "$optional_failures" "$failures" >&2
fi
if [ "$required_failures" -ne 0 ]; then
    exit 1
fi
exit 0
