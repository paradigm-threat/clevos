# Install clevos W3.1 desktop companion (Startup + Start Menu).
# Steam-style fullscreen by default (Explorer stays underneath).
# Usage: powershell -ExecutionPolicy Bypass -File Install-Clevos.ps1 [-Windowed] [-McpBase url]
param(
  [string]$Url = $(if ($env:CLEVOS_URL) { $env:CLEVOS_URL } else { "https://clevos.app/" }),
  [string]$McpBase = $(if ($env:CLEVOS_MCP_BASE) { $env:CLEVOS_MCP_BASE } else { "http://127.0.0.1:8080" }),
  [switch]$Windowed,
  [switch]$NoStartup
)

$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent $MyInvocation.MyCommand.Path
$InstallDir = Join-Path $env:LOCALAPPDATA "clevos"
New-Item -ItemType Directory -Force -Path $InstallDir | Out-Null

Copy-Item -Force (Join-Path $Root "Start-Clevos.cmd") (Join-Path $InstallDir "Start-Clevos.cmd")
Copy-Item -Force (Join-Path $Root "Restore-ClevosExplorer.cmd") (Join-Path $InstallDir "Restore-ClevosExplorer.cmd") -ErrorAction SilentlyContinue
Copy-Item -Force (Join-Path $Root "Check-ClevosUpdate.ps1") (Join-Path $InstallDir "Check-ClevosUpdate.ps1") -ErrorAction SilentlyContinue
Copy-Item -Force (Join-Path $Root "Uninstall-Clevos.ps1") (Join-Path $InstallDir "Uninstall-Clevos.ps1") -ErrorAction SilentlyContinue
if (Test-Path (Join-Path $Root "version.json")) {
  Copy-Item -Force (Join-Path $Root "version.json") (Join-Path $InstallDir "version.json")
}
# Persist URL + W3.1 fullscreen default for Start-Clevos.cmd / tray
$Fs = if ($Windowed) { "0" } else { "1" }
$EnvLines = @(
  ("set CLEVOS_URL=" + $Url),
  ("set CLEVOS_FULLSCREEN=" + $Fs),
  ("set CLEVOS_MCP_BASE=" + $McpBase)
)
Set-Content -Path (Join-Path $InstallDir "clevos.env.cmd") -Value ($EnvLines -join "`r`n") -Encoding ASCII

# Optional native tray binary if present in package
$TraySrc = Join-Path $Root "clevos-tray.exe"
if (Test-Path $TraySrc) {
  Copy-Item -Force $TraySrc (Join-Path $InstallDir "clevos-tray.exe")
}

$StartCmd = Join-Path $InstallDir "Start-Clevos.cmd"
$Wsh = New-Object -ComObject WScript.Shell

# Start Menu shortcut
$Programs = Join-Path $env:APPDATA "Microsoft\Windows\Start Menu\Programs"
$Lnk = Join-Path $Programs "clevos.lnk"
$Sc = $Wsh.CreateShortcut($Lnk)
$Sc.TargetPath = $StartCmd
$Sc.WorkingDirectory = $InstallDir
$Sc.Description = "clevos desktop shell"
$Sc.Save()

if (-not $NoStartup) {
  $Startup = Join-Path $env:APPDATA "Microsoft\Windows\Start Menu\Programs\Startup"
  $StLnk = Join-Path $Startup "clevos.lnk"
  $Sc2 = $Wsh.CreateShortcut($StLnk)
  $TrayExe = Join-Path $InstallDir "clevos-tray.exe"
  if (Test-Path $TrayExe) {
    $Sc2.TargetPath = $TrayExe
    $Sc2.Arguments = "--url `"$Url`""
  } else {
    $Sc2.TargetPath = $StartCmd
  }
  $Sc2.WorkingDirectory = $InstallDir
  $Sc2.Save()
}

# Launch once
if (Test-Path (Join-Path $InstallDir "clevos-tray.exe")) {
  Start-Process -FilePath (Join-Path $InstallDir "clevos-tray.exe") -ArgumentList @("--url", $Url) -WorkingDirectory $InstallDir
} else {
  Start-Process -FilePath $StartCmd
  # Fire update check in background
  $Check = Join-Path $InstallDir "Check-ClevosUpdate.ps1"
  if (Test-Path $Check) {
    Start-Process powershell -WindowStyle Hidden -ArgumentList @("-ExecutionPolicy", "Bypass", "-File", $Check)
  }
}

Write-Host "clevos installed to $InstallDir"
Write-Host "Start Menu: clevos.lnk  Startup: $(-not $NoStartup)"
Write-Host "URL: $Url"
Write-Host "Fullscreen (W3.1): $(-not $Windowed)  MCP: $McpBase"
Write-Host "Exit fullscreen: F11 / Alt+F4 / tray Quit (Explorer remains underneath)"
