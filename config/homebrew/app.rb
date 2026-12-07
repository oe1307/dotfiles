# frozen_string_literal: true

if OS.mac?
  tap 'domt4/autoupdate', trusted: { commands: ['autoupdate'] }
  tap 'yksr-melt/meltype', 'https://github.com/yksr-melt/Meltype.git', trusted: { casks: ['meltype'] }
  tap 'zerobrewhq/tap', 'https://github.com/zerobrewhq/homebrew-tap.git', trusted: true
  tap 'zerobrewhq/zerobrew', 'https://github.com/zerobrewhq/homebrew-tap.git', trusted: true
  brew 'mas'
  brew 'pinentry-mac'
  brew 'zerobrewhq/zerobrew/zerobrew'
  cask 'alt-tab'
  cask 'amical'
  cask 'beeper'
  cask 'bitwarden'
  cask 'box-drive'
  cask 'brave-browser'
  cask 'chatgpt'
  cask 'font-hackgen-nerd'
  cask 'font-symbols-only-nerd-font'
  cask 'libreoffice'
  cask 'yksr-melt/meltype/meltype'
  cask 'scroll-reverser'
  cask 'wezterm@nightly'
  cask 'wox'
  mas 'Clean Links', id: 6_747_395_062
  mas 'Pure Paste', id: 1_611_378_436
elsif OS.wsl?
  winget 'npiperelay', id: 'albertony.npiperelay'
  winget 'Bitwarden', id: 'Bitwarden.Bitwarden'
  winget 'Box', id: 'Box.Box'
  winget 'Brave', id: 'Brave.Brave'
  winget 'Webex', id: 'Cisco.Webex'
  winget 'Windows Terminal', id: 'Microsoft.WindowsTerminal'
  winget 'Wox', id: 'Wox.Wox'
  winget 'OpenAI.ChatGPT'
  winget '9PLM9XGG6VKS'
elsif OS.linux?
  tap 'zerobrewhq/tap'
  brew 'zerobrewhq/tap/zerobrew', trusted: true
  cask 'font-times-new-roman'
  flatpak 'com.bitwarden.desktop'
  flatpak 'com.brave.Browser'
  flatpak 'org.libreoffice.LibreOffice'
  flatpak 'org.wezfurlong.wezterm'
else
  raise 'Unsupported operating system'
end
