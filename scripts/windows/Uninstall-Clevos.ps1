$ErrorActionPreference = "SilentlyContinue"
$InstallDir = Join-Path $env:LOCALAPPDATA "clevos"
$Programs = Join-Path $env:APPDATA "Microsoft\Windows\Start Menu\Programs"
$Startup = Join-Path $env:APPDATA "Microsoft\Windows\Start Menu\Programs\Startup"
$ComponentsScript = Join-Path $InstallDir "Install-ClevertreeComponents.ps1"
if (Test-Path $ComponentsScript) {
  & powershell -ExecutionPolicy Bypass -File $ComponentsScript -Uninstall
}
Remove-Item -Force (Join-Path $Programs "clevos.lnk") -ErrorAction SilentlyContinue
Remove-Item -Force (Join-Path $Startup "clevos.lnk") -ErrorAction SilentlyContinue
Remove-Item -Recurse -Force $InstallDir -ErrorAction SilentlyContinue
Write-Host "clevos shortcuts and $InstallDir removed."
