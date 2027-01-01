#!/bin/sh
set -e
repo="$HOME/dotfiles"
config="$HOME/.config"
local_config="$HOME/.local/share/dotfiles/config"

# Only the managed files point into the repository. New files stay local.
install_tree() (
    [ ! -L "$2" ] || { echo "Unexpected symlink: $2" >&2; exit 1; }
    mkdir -p "$2"
    for src in "$1"/* "$1"/.[!.]* "$1"/..?*; do
        [ -e "$src" ] && [ ! -L "$src" ] || continue
        dst="$2/${src##*/}"
        if [ "$3" = copy ] && [ -L "$dst" ]; then continue; fi
        if [ "$2" = "$config" ] && [ -d "$src" ]; then
            app="$local_config/${src##*/}"
            if [ -d "$dst" ] && [ ! -L "$dst" ]; then
                [ ! -e "$app" ] && [ ! -L "$app" ] || { echo "Both exist: $dst and $app" >&2; exit 1; }
                mv "$dst" "$app"
                ln -snvi "$app" "$dst" || { mv "$app" "$dst"; exit 1; }
            fi
            install_tree "$src" "$app" link
            [ "$(readlink "$dst" 2>/dev/null)" = "$app" ] || ln -snvi "$app" "$dst"
        elif [ -d "$src" ]; then
            if [ -L "$dst" ] && [ "$(readlink "$dst")" = "$src" ]; then unlink "$dst"; fi
            install_tree "$src" "$dst" "$3"
        elif [ "$3" = copy ]; then
            [ ! -e "$dst" ] || [ -f "$dst" ] || exit 1
            cp -i "$src" "$dst"
        elif [ "$(readlink "$dst" 2>/dev/null)" != "$src" ]; then
            [ ! -d "$dst" ] || exit 1
            ln -snvi "$src" "$dst"
        fi
    done
)

for name in zshrc bashrc profile hushlogin; do
    src="$repo/shell/$name" dst="$HOME/.$name"
    [ -f "$src" ] && [ ! -d "$dst" ] || { echo "Invalid path: $name" >&2; exit 1; }
    [ "$(readlink "$dst" 2>/dev/null)" = "$src" ] || ln -snvi "$src" "$dst"
done

[ -d "$repo/config" ] && [ ! -L "$local_config" ] || exit 1
mkdir -p "$local_config"
case "$(cd "$local_config" && pwd -P)/" in
    "$(cd "$repo" && pwd -P)"/*) echo "Local config must be outside $repo" >&2; exit 1 ;;
esac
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
    set +e
    systemctl --user daemon-reload && systemctl --user enable --now brew-autoupdate.timer
    bin="$HOME/.local/share/zerobrew/prefix/bin"
    [ -d "$bin/docker" ] || [ "$(readlink "$bin/docker" 2>/dev/null)" = "$bin/podman" ] || ln -snvi "$bin/podman" "$bin/docker"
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
if ! launchctl list com.github.domt4.homebrew-autoupdate >/dev/null 2>&1; then
    brew autoupdate start 12h --upgrade --cleanup --immediate --sudo
fi
box="$HOME/Library/CloudStorage/Box-Box/"
[ -d "$HOME/Box" ] || [ "$(readlink "$HOME/Box" 2>/dev/null)" = "$box" ] || ln -snvi "$box" "$HOME/Box"
bin="/opt/zerobrew/bin"
[ -d "$bin/docker" ] || [ "$(readlink "$bin/docker" 2>/dev/null)" = "$bin/podman" ] || ln -snvi "$bin/podman" "$bin/docker"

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
