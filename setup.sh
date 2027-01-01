#!/bin/sh
set -e
repo="$HOME/dotfiles"
config="$HOME/.config"

link_config() {
    [ -L "$2" ] && [ "$(readlink "$2")" = "$1" ] && return 0
    [ -L "$2" ] || [ ! -e "$2" ] || [ -f "$2" ] || { echo "Cannot replace $2" >&2; return 1; }
    ln -snvi "$1" "$2"
}

# Merge existing directories, link new ones, and copy only for Windows.
install_config() (
    src=$1 dst=$2 mode=$3
    [ -e "$src" ] || { echo "Missing: $src" >&2; exit 1; }
    [ ! -L "$src" ] || exit 0
    if [ "$mode" = copy ]; then
        [ ! -L "$dst" ] || exit 0
        if [ ! -d "$src" ]; then
            [ ! -e "$dst" ] || [ -f "$dst" ] || exit 1
            cp -i "$src" "$dst"
            exit
        fi
    elif [ ! -d "$src" ] || [ ! -d "$dst" ] || [ -L "$dst" ]; then
        link_config "$src" "$dst"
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
# Keep the Flatpak shim outside the repository.
[ ! -L "$config" ] || { echo "Unexpected symlink: $config" >&2; exit 1; }
for path in homebrew homebrew/zerobrew_shims; do
    dir="$config/$path"
    if [ -L "$dir" ] && [ "$(readlink "$dir")" = "$repo/config/$path" ]; then unlink "$dir"; fi
    [ ! -L "$dir" ] || { echo "Unexpected symlink: $dir" >&2; exit 1; }
    mkdir -p "$dir"
done
install_config "$repo/config" "$config" link

os=$(uname)
if [ "$os" = Linux ]; then
    if [ -n "${WSL_DISTRO_NAME:-}" ] || grep -qi microsoft /proc/sys/kernel/osrelease; then
        home=$(powershell.exe -NoLogo -NoProfile -NonInteractive -Command \
            '[Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false); [Console]::WriteLine($HOME)')
        home=$(printf '%s' "$home" | tr -d '\r')
        [ -n "$home" ] || exit 1
        win=$(wslpath -u "$home")
        case "$win" in /*) [ -d "$win" ] || exit 1 ;; *) exit 1 ;; esac
        install_config "$repo/config" "$win/.config" copy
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
if [ -f "$config/clangd/config.yaml" ] && [ ! -e "$clangd" ] && [ ! -L "$clangd" ]; then
    mkdir -p "${clangd%/*}" && ln -s "$config/clangd/config.yaml" "$clangd"
fi
sh "$repo/macos/settings.sh"

chmod -R go-w /opt/homebrew/share
brew autoupdate delete
brew autoupdate start 12h --upgrade --cleanup --immediate --sudo
link_config "$HOME/Library/CloudStorage/Box-Box/" "$HOME/Box"
link_config "/opt/zerobrew/bin/podman" "/opt/zerobrew/bin/docker"

# Reload the Podman agent only after a verified update.
label=local.dotfiles.podman
src="$repo/launchd/$label.plist"
dst="$HOME/Library/LaunchAgents/$label.plist"
domain="gui/$(id -u)"
plutil -lint "$src" && mkdir -p "${dst%/*}" || exit 0
[ ! -L "$dst" ] && { [ ! -e "$dst" ] || [ -f "$dst" ]; } || exit 0
if ! cmp -s "$src" "$dst"; then
    cp -i "$src" "$dst" && cmp -s "$src" "$dst" || exit 0
    if launchctl print "$domain/$label" >/dev/null 2>&1; then
        launchctl bootout "$domain/$label" || exit 0
    fi
elif launchctl print "$domain/$label" >/dev/null 2>&1; then
    exit 0
fi
launchctl bootstrap "$domain" "$dst" || echo "Could not enable Podman LaunchAgent" >&2
