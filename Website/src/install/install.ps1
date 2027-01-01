# Installs the PB Studios app on Windows.
#
#   irm https://pbstudios.web.app/install.ps1 | iex
#
# It downloads the newest app installer from GitHub, checks its SHA-256 and runs it.
# The app installs for your user only (no administrator needed) and opens by itself.
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

$site = 'https://pbstudios.web.app'
$repo = 'bakipakilaki-cpu/RunForLife'
$asset = 'PB-Studios-Windows-Setup.exe'

Write-Host 'PB Studios: finding the newest version...'
$ver = (Invoke-RestMethod "$site/api/catalog.json").app.latest
if (-not $ver) { throw 'Could not reach pbstudios.web.app. Check your internet connection.' }
$tag = "app-v$ver"

$sum = $null
try {
  $rel = Invoke-RestMethod "https://api.github.com/repos/$repo/releases/tags/$tag" -Headers @{ 'User-Agent' = 'pbstudios-install' }
  $a = $rel.assets | Where-Object { $_.name -eq $asset } | Select-Object -First 1
  if ($a -and $a.digest) { $sum = ($a.digest -replace '^sha256:', '').ToUpperInvariant() }
} catch { }

$file = Join-Path ([IO.Path]::GetTempPath()) $asset
Write-Host "Downloading PB Studios $ver..."
Invoke-WebRequest "https://github.com/$repo/releases/download/$tag/$asset" -OutFile $file -UseBasicParsing

if ($sum) {
  $got = (Get-FileHash $file -Algorithm SHA256).Hash
  if ($got -ne $sum) { Remove-Item $file -Force; throw 'The downloaded file is damaged (checksum does not match). Please try again.' }
  Write-Host 'Checksum OK.'
}

# First install only: one anonymous +1 for the download counter.
$had = @('PB Studios', 'pb-studios', 'pb-studios-app') | Where-Object { Test-Path (Join-Path $env:LOCALAPPDATA "Programs\$_") }
if (-not $had) {
  try { Invoke-RestMethod "https://pb-studios-default-rtdb.europe-west1.firebasedatabase.app/realDownloads/app/windows.json" -Method Put -Body '{".sv":{"increment":1}}' -ContentType 'application/json' -TimeoutSec 10 | Out-Null } catch { }
}

Write-Host 'Installing...'
Start-Process -FilePath $file -Wait
Remove-Item $file -Force -ErrorAction SilentlyContinue
Write-Host 'Done. PB Studios is on your desktop and in the Start menu. Enjoy!'
