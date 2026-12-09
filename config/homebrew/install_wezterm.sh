powershell.exe -NoProfile -Command '
    $ErrorActionPreference = "Stop"
    $release = Invoke-RestMethod "https://api.github.com/repos/wezterm/wezterm/releases/tags/nightly"
    $asset = $release.assets | Where-Object { $_.name -eq "WezTerm-nightly-setup.exe" }
    $file = Join-Path $env:TEMP $asset.name
    Invoke-WebRequest $asset.browser_download_url -OutFile $file
    $hash = (Get-FileHash $file -Algorithm SHA256).Hash
    if ($asset.digest -ne "sha256:$hash") {
        throw "SHA-256 mismatch"
    }
    Start-Process -FilePath $file -Wait
'
