#!/bin/sh
set -e

repo="$HOME/dotfiles"
config="$HOME/.config"

link_config() {
    if [ -L "$2" ] && [ "$(readlink "$2")" = "$1" ]; then return 0; fi
    if [ -e "$2" ] && [ ! -L "$2" ] && [ ! -f "$2" ]; then
        echo "Skipping non-regular destination: $2" >&2
        return 1
    fi
    ln -snvi "$1" "$2"
}

# Link whole directories where possible. Merge existing ones file by file.
install_config() (
    src=$1 dst=$2 mode=$3
    [ -e "$src" ] || { echo "Missing: $src" >&2; exit 1; }
    [ ! -L "$src" ] || exit 0
    if [ "$mode" = link ]; then
        if [ ! -d "$src" ] || [ ! -d "$dst" ] || [ -L "$dst" ]; then
            link_config "$src" "$dst"
            exit
        fi
    elif [ -L "$dst" ]; then
        echo "Skipping symlink: $dst" >&2
        exit 0
    elif [ ! -d "$src" ]; then
        [ ! -e "$dst" ] || [ -f "$dst" ] || exit 1
        cp -i "$src" "$dst"
        exit
    fi
    mkdir -p "$dst"
    for file in "$src"/* "$src"/.[!.]* "$src"/..?*; do
        [ -e "$file" ] || continue
        install_config "$file" "$dst/${file##*/}" "$mode"
    done
)

for name in zshrc bashrc profile hushlogin; do
    install_config "$repo/shell/$name" "$HOME/.$name" link
done

# Keep the Flatpak shim outside the repository, including on upgrades.
[ ! -L "$config" ] || { echo "Unexpected symlink: $config" >&2; exit 1; }
for path in homebrew homebrew/zerobrew_shims; do
    dir="$config/$path"
    if [ -L "$dir" ]; then
        [ "$(readlink "$dir")" = "$repo/config/$path" ] || { echo "Unexpected symlink: $dir" >&2; exit 1; }
        unlink "$dir"
    fi
    mkdir -p "$dir"
done
install_config "$repo/config" "$config" link

os=$(uname)
if [ "$os" = Linux ]; then
    if [ -n "${WSL_DISTRO_NAME:-}" ] || grep -qi microsoft /proc/sys/kernel/osrelease; then
        win_home=$(powershell.exe -NoLogo -NoProfile -NonInteractive -Command \
            '[Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false); [Console]::WriteLine($HOME)')
        win_home=$(printf '%s' "$win_home" | tr -d '\r')
        [ -n "$win_home" ] || exit 1
        win_home=$(wslpath -u "$win_home")
        case "$win_home" in
            /*) [ -d "$win_home" ] || exit 1 ;;
            *) exit 1 ;;
        esac
        install_config "$repo/config" "$win_home/.config" copy
    fi
    if [ -x /usr/bin/flatpak ]; then
        link_config "$repo/bin/flatpak" "$config/homebrew/zerobrew_shims/flatpak"
        "$repo/bin/flatpak" remote-add --user --if-not-exists \
            flathub https://dl.flathub.org/repo/flathub.flatpakrepo
        "$repo/bin/flatpak" remote-add --user --if-not-exists \
            flatpark https://dl.flatpark.org/flatpark.flatpakrepo
    fi

    # Optional Linux services and aliases.
    set +e
    systemctl --user daemon-reload && systemctl --user enable --now brew-autoupdate.timer
    bin="$HOME/.local/share/zerobrew/prefix/bin"
    link_config "$bin/podman" "$bin/docker"
fi

[ "$os" = Darwin ] || exit 0
# macOS preferences are independent; continue if a tool is unavailable.
set +e
clangd="$HOME/Library/Preferences/clangd"
if [ -f "$config/clangd/config.yaml" ] && [ ! -e "$clangd/config.yaml" ] && [ ! -L "$clangd/config.yaml" ]; then
    mkdir -p "$clangd" && ln -s "$config/clangd/config.yaml" "$clangd/config.yaml"
fi

for storage in Network Local USB; do
    defaults write com.apple.desktopservices "DSDontWrite${storage}Stores" true
done
defaults write -g com.apple.trackpad.scaling -int 3
defaults write -g com.apple.sound.beep.volume -float 0.0
defaults write com.apple.screencapture location -string "$HOME/Downloads"
defaults write com.apple.screencapture type -string "png"
defaults write NSGlobalDomain AppleShowAllExtensions -bool true
defaults write com.apple.finder ShowPathbar -bool true
defaults write com.apple.finder _FXSortFoldersFirst -bool true
defaults write -g KeyRepeat -int 2
defaults write -g InitialKeyRepeat -int 15
defaults write com.apple.dock tilesize -int 16
defaults write com.apple.dock autohide -bool true
defaults write com.apple.screencapture show-thumbnail -bool false
defaults write com.apple.AppleMultitouchTrackpad FirstClickThreshold -int 0
defaults write com.apple.AppleMultitouchTrackpad SecondClickThreshold -int 0
defaults write com.apple.AppleMultitouchTrackpad Clicking -bool true
defaults write com.apple.driver.AppleBluetoothMultitouch.trackpad Clicking -bool true
defaults -currentHost write -g com.apple.mouse.tapBehavior -int 1
defaults write com.microsoft.Powerpoint NSUserKeyEquivalents -dict-add "数式" "^e"
defaults write -g AppleEnableSwipeNavigateWithScrolls -bool false
defaults write com.apple.AppleMultitouchTrackpad ForceSuppressed -bool true
defaults write com.apple.dock orientation -string left

# Only active Wi-Fi and wired services.
networksetup -listnetworkserviceorder | awk '
    /^\([0-9]+\) / { sub(/^\([0-9]+\) /, ""); name = $0; next }
    /^\(\*\) / { name = ""; next }
    /^\(Hardware Port: (Wi-Fi,|[^,]*Ethernet|[^,]*LAN)/ && name != "" { print name }
    /^\(Hardware Port: / { name = "" }
' | while IFS= read -r service; do
    current=$(networksetup -getdnsservers "$service") || continue
    case "$current" in
        "$(printf '8.8.8.8\n8.8.4.4')"|"$(printf '8.8.4.4\n8.8.8.8')") continue ;;
    esac
    sudo networksetup -setdnsservers "$service" 8.8.8.8 8.8.4.4
done

if [ "$(nvram BootPreference 2>/dev/null)" != "$(printf 'BootPreference\t%%00')" ]; then
    sudo nvram BootPreference=%00
fi
chmod -R go-w /opt/homebrew/share
brew autoupdate delete
brew autoupdate start 12h --upgrade --cleanup --immediate --sudo
link_config "$HOME/Library/CloudStorage/Box-Box/" "$HOME/Box"
link_config "/opt/zerobrew/bin/podman" "/opt/zerobrew/bin/docker"

# Reload the Podman agent only when its plist changes.
enable_podman_agent() (
    label=local.dotfiles.podman
    src="$repo/launchd/$label.plist"
    dst="$HOME/Library/LaunchAgents/$label.plist"
    domain="gui/$(id -u)"

    plutil -lint "$src" || exit 1
    mkdir -p "${dst%/*}" || exit 1
    [ ! -L "$dst" ] && { [ ! -e "$dst" ] || [ -f "$dst" ]; } || exit 1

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

enable_podman_agent || echo "Could not enable Podman LaunchAgent" >&2
