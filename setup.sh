#!/bin/sh
set -e
repo="$HOME/dotfiles" config="$HOME/.config"

link_config() {
    [ -L "$2" ] && [ "$(readlink "$2")" = "$1" ] && return 0
    [ -L "$2" ] || [ ! -e "$2" ] || [ -f "$2" ] || { echo "Cannot replace $2" >&2; return 1; }
    ln -snvi "$1" "$2"
}
# Merge existing directories; keep real parents for the Flatpak shim.
install_tree() (
    [ -d "$1" ] && [ ! -L "$2" ] || { echo "Invalid config path: $1 or $2" >&2; exit 1; }
    mkdir -p "$2"
    for src in "$1"/* "$1"/.[!.]* "$1"/..?*; do
        [ -e "$src" ] && [ ! -L "$src" ] || continue
        dst="$2/${src##*/}"
        if [ "$3" = copy ] && [ -L "$dst" ]; then continue; fi
        if [ "$dst" = "$config/homebrew" ] || [ "$dst" = "$config/homebrew/zerobrew_shims" ]; then
            if [ -L "$dst" ] && [ "$(readlink "$dst")" = "$src" ]; then unlink "$dst"; fi
            install_tree "$src" "$dst" "$3"
        elif [ -d "$src" ] && [ ! -L "$dst" ] && { [ "$3" = copy ] || [ -d "$dst" ]; }; then
            install_tree "$src" "$dst" "$3"
        elif [ "$3" = link ]; then
            link_config "$src" "$dst"
        else
            [ ! -e "$dst" ] || [ -f "$dst" ] || exit 1
            cp -i "$src" "$dst"
        fi
    done
)
for name in zshrc bashrc profile hushlogin; do
    [ -f "$repo/shell/$name" ] || { echo "Missing: $name" >&2; exit 1; }
    link_config "$repo/shell/$name" "$HOME/.$name"
done
install_tree "$repo/config" "$config" link

os=$(uname)
if [ "$os" = Linux ]; then
    if [ -n "${WSL_DISTRO_NAME:-}" ] || grep -qi microsoft /proc/sys/kernel/osrelease; then
        home=$(powershell.exe -NoLogo -NoProfile -NonInteractive -Command \
            '[Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false); [Console]::WriteLine($HOME)')
        home=$(printf '%s' "$home" | tr -d '\r')
        win=$(wslpath -u "${home:?Missing Windows home}")
        case "$win" in /*) [ -d "$win" ] || exit 1 ;; *) exit 1 ;; esac
        install_tree "$repo/config" "$win/.config" copy
    fi
    if [ -x /usr/bin/flatpak ]; then
        link_config "$repo/bin/flatpak" "$config/homebrew/zerobrew_shims/flatpak"
        "$repo/bin/flatpak" remote-add --user --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
        "$repo/bin/flatpak" remote-add --user --if-not-exists flatpark https://dl.flatpark.org/flatpark.flatpakrepo
    fi
    set +e
    systemctl --user daemon-reload && systemctl --user enable --now brew-autoupdate.timer
    bin="$HOME/.local/share/zerobrew/prefix/bin"
    link_config "$bin/podman" "$bin/docker"
fi

[ "$os" = Darwin ] || exit 0
set +e
clangd="$HOME/Library/Preferences/clangd/config.yaml"
[ -f "$config/clangd/config.yaml" ] && [ ! -e "$clangd" ] && [ ! -L "$clangd" ] &&
    mkdir -p "${clangd%/*}" && ln -s "$config/clangd/config.yaml" "$clangd"
for disk in Network Local USB; do defaults write com.apple.desktopservices "DSDontWrite${disk}Stores" true; done
defaults write -g com.apple.trackpad.scaling -int 3
defaults write -g com.apple.sound.beep.volume -float 0.0
defaults write com.apple.screencapture location -string "$HOME/Downloads"
defaults write com.apple.screencapture type -string "png"
defaults write NSGlobalDomain AppleShowAllExtensions -bool true
for key in ShowPathbar _FXSortFoldersFirst; do defaults write com.apple.finder "$key" -bool true; done
defaults write -g KeyRepeat -int 2
defaults write -g InitialKeyRepeat -int 15
defaults write com.apple.dock tilesize -int 16
defaults write com.apple.dock autohide -bool true
defaults write com.apple.screencapture show-thumbnail -bool false
for key in FirstClickThreshold SecondClickThreshold; do defaults write com.apple.AppleMultitouchTrackpad "$key" -int 0; done
defaults write com.apple.AppleMultitouchTrackpad Clicking -bool true
defaults write com.apple.driver.AppleBluetoothMultitouch.trackpad Clicking -bool true
defaults -currentHost write -g com.apple.mouse.tapBehavior -int 1
defaults write com.microsoft.Powerpoint NSUserKeyEquivalents -dict-add "数式" "^e"
defaults write -g AppleEnableSwipeNavigateWithScrolls -bool false
defaults write com.apple.AppleMultitouchTrackpad ForceSuppressed -bool true
defaults write com.apple.dock orientation -string left

networksetup -listnetworkserviceorder | awk '
    /^\([0-9]+\) / { sub(/^\([0-9]+\) /, ""); name = $0; next }
    /^\(Hardware Port: (Wi-Fi,|[^,]*Ethernet|[^,]*LAN)/ && name != "" { print name }
    /^\(\*\) |^\(Hardware Port: / { name = "" }
' | while IFS= read -r service; do
    current=$(networksetup -getdnsservers "$service") || continue
    [ "$current" = "$(printf '8.8.8.8\n8.8.4.4')" ] || [ "$current" = "$(printf '8.8.4.4\n8.8.8.8')" ] ||
        sudo networksetup -setdnsservers "$service" 8.8.8.8 8.8.4.4
done
[ "$(nvram BootPreference 2>/dev/null)" = "$(printf 'BootPreference\t%%00')" ] || sudo nvram BootPreference=%00
chmod -R go-w /opt/homebrew/share
brew autoupdate delete
brew autoupdate start 12h --upgrade --cleanup --immediate --sudo
link_config "$HOME/Library/CloudStorage/Box-Box/" "$HOME/Box"
link_config "/opt/zerobrew/bin/podman" "/opt/zerobrew/bin/docker"

label=local.dotfiles.podman
src="$repo/launchd/$label.plist" dst="$HOME/Library/LaunchAgents/$label.plist"
domain="gui/$(id -u)"
plutil -lint "$src" && mkdir -p "${dst%/*}" || exit 0
[ ! -L "$dst" ] && { [ ! -e "$dst" ] || [ -f "$dst" ]; } || exit 0
if ! cmp -s "$src" "$dst"; then
    cp -i "$src" "$dst" && cmp -s "$src" "$dst" || exit 0
    launchctl print "$domain/$label" >/dev/null 2>&1 && launchctl bootout "$domain/$label"
fi
launchctl print "$domain/$label" >/dev/null 2>&1 || launchctl bootstrap "$domain" "$dst" || exit 0
