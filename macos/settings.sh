#!/bin/sh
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

[ "$(nvram BootPreference 2>/dev/null)" = "$(printf 'BootPreference\t%%00')" ] || sudo nvram BootPreference=%00
