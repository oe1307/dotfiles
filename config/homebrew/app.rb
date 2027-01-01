# frozen_string_literal: true

brew 'zerobrewhq/tap/zerobrew', trusted: true
cask 'font-hackgen-nerd', args: { fontdir: '~/.local/share/fonts' }
cask 'font-symbols-only-nerd-font'
cask 'font-times-new-roman'

if OS.mac?
  tap 'domt4/autoupdate', trusted: { commands: ['autoupdate'] }
  brew 'mas'
  brew 'pinentry-mac'
  cask 'bitwarden'
  cask 'box-drive'
  cask 'brave-browser'
  cask 'tinycast'
  cask 'wezterm@nightly'
  mas 'Clean Links', id: 6_747_395_062
  mas 'Pure Paste', id: 1_611_378_436
elsif OS.wsl?
  winget 'albertony.npiperelay'
  winget 'BinaryFortress.ClipboardFusion'
  winget 'Bitwarden.Bitwarden'
  winget 'Box.Box'
  winget 'Brave.Brave'
  winget 'Flow-Launcher.Flow-Launcher'
  winget 'wez.wezterm'
else
  raise 'Unsupported operating system'
end
