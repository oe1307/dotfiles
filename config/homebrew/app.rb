# frozen_string_literal: true

tap 'zerobrewhq/tap', trusted: true
brew 'zerobrewhq/tap/zerobrew', trusted: true
cask 'font-hackgen', args: { fontdir: '~/.local/share/fonts' }
cask 'font-hackgen-nerd', args: { fontdir: '~/.local/share/fonts' }
cask 'font-symbols-only-nerd-font'
cask 'font-times-new-roman'

if OS.mac?
  tap 'domt4/autoupdate', trusted: { commands: ['autoupdate'] }
  tap 'yksr-melt/meltype', 'https://github.com/yksr-melt/Meltype.git', trusted: { casks: ['meltype'] }
  brew 'mas'
  brew 'pinentry-mac'
  cask 'alt-tab'
  cask 'amical'
  cask 'bitwarden'
  cask 'box-drive'
  cask 'brave-browser'
  cask 'libreoffice'
  cask 'yksr-melt/meltype/meltype'
  cask 'scroll-reverser'
  cask 'wezterm@nightly'
  cask 'wox'
  mas 'Clean Links', id: 6_747_395_062
  mas 'Pure Paste', id: 1_611_378_436
elsif OS.wsl?
  winget 'albertony.npiperelay'
  winget 'Bitwarden.Bitwarden'
  winget 'Box.Box'
  winget 'Brave.Brave'
  winget 'Cisco.Webex'
  winget 'TheDocumentFoundation.LibreOffice'
  winget 'wez.wezterm'
  winget 'Wox.Wox'
elsif OS.linux?
  flatpak 'com.automattic.Beeper', remote: 'flatpark'
  flatpak 'com.bitwarden.desktop'
  flatpak 'com.brave.Browser'
  flatpak 'com.openai.ChatGPT', remote: 'flatpark'
  flatpak 'org.wezfurlong.wezterm'
else
  raise 'Unsupported operating system'
end
