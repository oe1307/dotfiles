mkdir $HOME/.homebrew && curl -L https://github.com/Homebrew/brew/tarball/main | tar xz --strip 1 -C $HOME/.homebrew

if [ -n "${XDG_CONFIG_HOME:-}" ]; then
    config_dir="$XDG_CONFIG_HOME/homebrew"
elif [ -n "${HOMEBREW_XDG_CONFIG_HOME:-}" ]; then
    config_dir="$HOMEBREW_XDG_CONFIG_HOME/homebrew"
else
    config_dir="$HOME/.homebrew"
fi

if [ -d "$config_dir" ]; then
    chmod go-w "$config_dir"
fi

if command -v flatpak >/dev/null 2>&1; then
    sudo flatpak remote-add --system --if-not-exists \
        flathub https://dl.flathub.org/repo/flathub.flatpakrepo
fi
