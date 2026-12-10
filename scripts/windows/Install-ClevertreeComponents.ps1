# Install the pinned clevertree-components release (native Music + Chat) for this user.
# Called by Install-Clevos.ps1; also runs on its own.
#
#   powershell -ExecutionPolicy Bypass -File Install-ClevertreeComponents.ps1 [-Autostart] [-Uninstall]
#
# Pin: components.version.json (schema clevertree-components.version.v1) from -Pin (path or URL),
#   else beside this script, else the repo root, else $CLEVOS_INSTALL_BASE/components.version.json.
# The bundle zip is checked against the pinned sha256; a mismatch aborts the install.
# Installs to %LOCALAPPDATA%\clevos\components, registers clevertree:// under
# HKCU\Software\Classes\clevertree (handled by clevertree-music.exe, which hands other components'
# links to their .exe), and adds Start-menu shortcuts. -Autostart starts Music at login (bar + tray).
# -DryRun downloads and verifies only.
param(
  [string]$Pin = $env:CLEVERTREE_COMPONENTS_PIN,
  [switch]$Autostart,
  [switch]$Uninstall,
  [switch]$Required,
  [switch]$DryRun
)
$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"

$Base = if ($env:CLEVOS_INSTALL_BASE) { $env:CLEVOS_INSTALL_BASE } else {
  "https://github.com/paradigm-threat/clevos/releases/latest/download"
}
$InstallDir = Join-Path $env:LOCALAPPDATA "clevos\components"
$Programs = Join-Path $env:APPDATA "Microsoft\Windows\Start Menu\Programs"
$MenuDir = Join-Path $Programs "Clevertree"
$StartupLnk = Join-Path $Programs "Startup\Clevertree Music.lnk"
$SchemeKey = "HKCU:\Software\Classes\clevertree"
$Apps = @(
  @{ Binary = "clevertree-music"; Title = "Clevertree Music" },
  @{ Binary = "clevertree-chat"; Title = "Clevertree Chat" }
)

function Log([string]$m) { Write-Host "clevertree-components: $m" }
function Skip([string]$m) {
  if ($Required -or $env:CLEVERTREE_COMPONENTS_REQUIRED -eq "1") { throw "clevertree-components: $m" }
  Log "skipped: $m"
  exit 0
}
# file:// (local or UNC mirror) is copied; Invoke-WebRequest only speaks http(s) on PowerShell 7.
function Get-Url([string]$Url, [string]$OutFile) {
  if ($Url -match '^file://') { Copy-Item -Force ([uri]$Url).LocalPath $OutFile }
  else { Invoke-WebRequest -Uri $Url -OutFile $OutFile -UseBasicParsing }
}
function Stop-Components {
  foreach ($a in $Apps) { Get-Process -Name $a.Binary -ErrorAction SilentlyContinue | Stop-Process -Force }
}

if ($Uninstall) {
  Stop-Components
  Remove-Item -Recurse -Force $SchemeKey -ErrorAction SilentlyContinue
  Remove-Item -Recurse -Force $MenuDir -ErrorAction SilentlyContinue
  Remove-Item -Force $StartupLnk -ErrorAction SilentlyContinue
  Remove-Item -Recurse -Force $InstallDir -ErrorAction SilentlyContinue
  Log "removed"
  exit 0
}

$Tmp = Join-Path ([System.IO.Path]::GetTempPath()) ("ct-components-" + [guid]::NewGuid().ToString("n"))
New-Item -ItemType Directory -Force -Path $Tmp | Out-Null
try {
  # --- pin ---
  if (-not $Pin) {
    foreach ($c in @((Join-Path $PSScriptRoot "components.version.json"), (Join-Path $PSScriptRoot "..\..\components.version.json"))) {
      if (Test-Path $c) { $Pin = $c; break }
    }
  }
  if (-not $Pin) { $Pin = "$Base/components.version.json" }
  $PinFile = Join-Path $Tmp "components.version.json"
  if ($Pin -match '^(https?|file)://') {
    try { Get-Url $Pin $PinFile } catch { Skip "no pin at $Pin" }
  } else {
    Copy-Item -Force $Pin $PinFile
  }
  $Doc = Get-Content -Raw $PinFile | ConvertFrom-Json
  if ($Doc.schema -ne "clevertree-components.version.v1") { throw "unexpected pin schema in $Pin" }
  Log "pinned $($Doc.version) ($($Doc.tag))"

  $Asset = $null
  if ($Doc.platforms.'windows-x86_64') { $Asset = $Doc.platforms.'windows-x86_64'.bundle }
  if (-not $Asset -or -not $Asset.url -or -not $Asset.sha256) {
    Skip "windows-x86_64 bundle is not in the pin (status: $($Doc.status))"
  }

  # --- download + verify ---
  $Zip = Join-Path $Tmp $Asset.name
  Log "downloading $($Asset.url)"
  Get-Url $Asset.url $Zip
  $Got = (Get-FileHash -Algorithm SHA256 -Path $Zip).Hash.ToLowerInvariant()
  if ($Got -ne $Asset.sha256.ToLowerInvariant()) {
    throw "clevertree-components: sha256 mismatch for $($Asset.url) (want $($Asset.sha256), got $Got)"
  }
  if ($DryRun) { Log "dry run: verified $Zip"; exit 0 }

  # --- install ---
  Expand-Archive -Path $Zip -DestinationPath (Join-Path $Tmp "x") -Force
  $Top = Get-ChildItem (Join-Path $Tmp "x") -Directory | Select-Object -First 1
  Stop-Components
  if (Test-Path $InstallDir) { Remove-Item -Recurse -Force $InstallDir }
  New-Item -ItemType Directory -Force -Path $InstallDir | Out-Null
  Copy-Item -Recurse -Force (Join-Path $Top.FullName "*") $InstallDir
  $Music = Join-Path $InstallDir "bin\clevertree-music.exe"

  # clevertree:// → Music (it hands links for other components to their .exe beside it).
  New-Item -Force -Path $SchemeKey | Out-Null
  Set-ItemProperty -Path $SchemeKey -Name "(default)" -Value "URL:Clevertree component"
  New-ItemProperty -Force -Path $SchemeKey -Name "URL Protocol" -Value "" -PropertyType String | Out-Null
  New-Item -Force -Path "$SchemeKey\DefaultIcon" | Out-Null
  Set-ItemProperty -Path "$SchemeKey\DefaultIcon" -Name "(default)" -Value "`"$Music`",0"
  New-Item -Force -Path "$SchemeKey\shell\open\command" | Out-Null
  Set-ItemProperty -Path "$SchemeKey\shell\open\command" -Name "(default)" -Value "`"$Music`" `"%1`""

  # Start menu (+ optional Startup entry: Music's bar and tray icon at login).
  $Wsh = New-Object -ComObject WScript.Shell
  New-Item -ItemType Directory -Force -Path $MenuDir | Out-Null
  foreach ($a in $Apps) {
    $Sc = $Wsh.CreateShortcut((Join-Path $MenuDir "$($a.Title).lnk"))
    $Sc.TargetPath = Join-Path $InstallDir "bin\$($a.Binary).exe"
    $Sc.WorkingDirectory = Join-Path $InstallDir "bin"
    $Sc.IconLocation = (Join-Path $InstallDir "icons\$($a.Binary).ico") + ",0"
    $Sc.Description = $a.Title
    $Sc.Save()
  }
  if ($Autostart -or $env:CLEVOS_COMPONENTS_AUTOSTART -eq "1") {
    $Sc = $Wsh.CreateShortcut($StartupLnk)
    $Sc.TargetPath = $Music
    $Sc.WorkingDirectory = Join-Path $InstallDir "bin"
    $Sc.IconLocation = (Join-Path $InstallDir "icons\clevertree-music.ico") + ",0"
    $Sc.Save()
  } else {
    Remove-Item -Force $StartupLnk -ErrorAction SilentlyContinue
  }

  Log "installed $($Doc.version) -> $InstallDir"
  Log "  Start menu: Clevertree\Clevertree Music, Clevertree\Clevertree Chat"
  Log "  open: start clevertree://component/ct-music"
} finally {
  Remove-Item -Recurse -Force $Tmp -ErrorAction SilentlyContinue
}
