#!/bin/sh

# dotfiles
ln -snvf "$HOME/dotfiles/shell/zshrc" "$HOME/.zshrc"
ln -snvf "$HOME/dotfiles/shell/bashrc" "$HOME/.bashrc"
ln -snvf "$HOME/dotfiles/shell/profile" "$HOME/.profile"
ln -snvf "$HOME/dotfiles/shell/hushlogin" "$HOME/.hushlogin"
mkdir -p "$HOME/.config"
for file in $(ls "$HOME/dotfiles/config"); do
    ln -snvf "$HOME/dotfiles/config/$file" "$HOME/.config/$file"
done

# macOS settings
if [ "$(uname)" = "Darwin" ]; then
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
    [ "$(nvram BootPreference 2>/dev/null)" = "$(printf 'BootPreference\t%%00')" ] || sudo nvram BootPreference=%00
    chmod -R go-w /opt/homebrew/share
    if ! launchctl list com.github.domt4.homebrew-autoupdate >/dev/null 2>&1; then
        brew autoupdate start 12h --upgrade --cleanup --immediate --sudo
    fi

    # brew autoupdate start 12h --upgrade --cleanup --immediate --sudo 2>/dev/null
    # ln -snvf "$HOME/Library/CloudStorage/Box-Box/" "$HOME/Box"
    # ln -snvf "/opt/zerobrew/bin/podman" "/opt/zerobrew/bin/docker"

    clangd="$HOME/Library/Preferences/clangd/config.yaml"
    [ -f "$config/clangd/config.yaml" ] && [ ! -e "$clangd" ] && [ ! -L "$clangd" ] &&
        mkdir -p "${clangd%/*}" && ln -s "$config/clangd/config.yaml" "$clangd"

    box="$HOME/Library/CloudStorage/Box-Box/"
    [ -d "$HOME/Box" ] || [ "$(readlink "$HOME/Box" 2>/dev/null)" = "$box" ] || ln -snvi "$box" "$HOME/Box"

    bin="/opt/zerobrew/bin"
    [ -d "$bin/docker" ] || [ "$(readlink "$bin/docker" 2>/dev/null)" = "$bin/podman" ] || ln -snvi "$bin/podman" "$bin/docker"

    networksetup -listnetworkserviceorder | awk '
        /^\([0-9]+\) / { sub(/^\([0-9]+\) /, ""); name = $0; next }
        /^\(Hardware Port: (Wi-Fi,|[^,]*Ethernet|[^,]*LAN)/ && name != "" { print name }
        /^\(\*\) |^\(Hardware Port: / { name = "" }
    ' | while IFS= read -r service; do
        current=$(networksetup -getdnsservers "$service") || continue
        [ "$current" = "$(printf '8.8.8.8\n8.8.4.4')" ] || [ "$current" = "$(printf '8.8.4.4\n8.8.8.8')" ] ||
            sudo networksetup -setdnsservers "$service" 8.8.8.8 8.8.4.4
    done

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

elif [ -n "${WSL_DISTRO_NAME:-}" ]; then
    systemctl --user daemon-reload && systemctl --user enable --now brew-autoupdate.timer

    bin="$HOME/.local/share/zerobrew/prefix/bin"
    [ -d "$bin/docker" ] || [ "$(readlink "$bin/docker" 2>/dev/null)" = "$bin/podman" ] || ln -snvi "$bin/podman" "$bin/docker"

    home=$(powershell.exe -NoLogo -NoProfile -NonInteractive -Command \
        '[Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false); [Console]::WriteLine($HOME)')
    home=$(printf '%s' "$home" | tr -d '\r')
    win=$(wslpath -u "${home:?Missing Windows home}")
    case "$win" in /*) [ -d "$win" ] || exit 1 ;; *) exit 1 ;; esac
    install_tree "$repo/config" "$win/.config" copy

fi
