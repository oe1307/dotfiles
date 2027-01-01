#!/bin/sh
set -e

repo="$HOME/dotfiles"

link_config() {
    [ -e "$1" ] || { echo "Missing: $1" >&2; return 1; }
    if [ -L "$2" ] && [ "$(readlink "$2")" = "$1" ]; then
        return 0
    elif [ -d "$2" ] && [ ! -L "$2" ]; then
        # Merge directories left by the old copy-based setup.
        [ -d "$1" ] || { echo "Directory in the way: $2" >&2; return 1; }
        for entry in "$1"/* "$1"/.[!.]* "$1"/..?*; do
            [ -e "$entry" ] || continue
            link_config "$entry" "$2/${entry##*/}"
        done
    else
        ln -snvi "$1" "$2"
    fi
}

for file in "$repo"/shell/*; do
    link_config "$file" "$HOME/.${file##*/}"
done
mkdir -p "$HOME/.config"
for file in "$repo"/config/*; do
    link_config "$file" "$HOME/.config/${file##*/}"
done
