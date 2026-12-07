# Homebrew-managed applications and OS-specific prerequisites.
# Shared CLI packages remain in Brewfile for ZeroBrew.

if OS.mac?
  tap "domt4/autoupdate", trusted: { commands: ["autoupdate"] }
  tap "yksr-melt/meltype", "https://github.com/yksr-melt/Meltype.git", trusted: { casks: ["meltype"] }
  tap "zerobrewhq/tap", "https://github.com/zerobrewhq/homebrew-tap.git", trusted: true
  tap "zerobrewhq/zerobrew", "https://github.com/zerobrewhq/homebrew-tap.git", trusted: true
  brew "mas"
  brew "pinentry-mac"
  brew "zerobrewhq/zerobrew/zerobrew"
  cask "alt-tab"
  cask "amical"
  cask "beeper"
  cask "bitwarden"
  cask "box-drive"
  cask "brave-browser"
  cask "chatgpt"
  cask "font-hackgen-nerd"
  cask "font-symbols-only-nerd-font"
  cask "libreoffice"
  cask "yksr-melt/meltype/meltype"
  cask "scroll-reverser"
  cask "wezterm@nightly"
  cask "wox"
  mas "Clean Links", id: 6747395062
  mas "Pure Paste", id: 1611378436
elsif OS.linux?
  tap "zerobrewhq/tap"
  brew "zerobrewhq/tap/zerobrew", trusted: true
  cask "font-times-new-roman"

  if OS.wsl?
    winget "npiperelay", id: "albertony.npiperelay", source: "winget"
    winget "Bitwarden", id: "Bitwarden.Bitwarden", source: "winget"
    winget "Box", id: "Box.Box", source: "winget"
    winget "Brave", id: "Brave.Brave", source: "winget"
    winget "Webex", id: "Cisco.Webex", source: "winget"
    winget "Windows Terminal", id: "Microsoft.WindowsTerminal", source: "winget"
    winget "Wox", id: "Wox.Wox", source: "winget"
    winget "OpenAI.ChatGPT"
    winget "9PLM9XGG6VKS", source: "msstore"
  else
    # Requires Flatpak and the system-wide flathub remote.
    flatpak "com.bitwarden.desktop"
    flatpak "com.brave.Browser"
    flatpak "org.libreoffice.LibreOffice"
    flatpak "org.wezfurlong.wezterm"

    # Box Drive: no official Linux client.
    # Webex, Wox, ChatGPT, Beeper and Meltype: no verified Flathub package.
  end
else
  raise "Unsupported operating system"
end
