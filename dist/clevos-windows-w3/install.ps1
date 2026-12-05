# One-liner entry: irm <release-url>/install.ps1 | iex
$ErrorActionPreference = "Stop"
$Base = if ($env:CLEVOS_INSTALL_BASE) {
  $env:CLEVOS_INSTALL_BASE
} else {
  "https://github.com/paradigm-threat/clevos/releases/latest/download"
}
$ZipUrl = "$Base/clevos-windows-w3.zip"
$Tmp = Join-Path $env:TEMP ("clevos-w3-" + [guid]::NewGuid().ToString("n"))
New-Item -ItemType Directory -Path $Tmp | Out-Null
$Zip = Join-Path $Tmp "clevos-windows-w3.zip"
Write-Host "Downloading $ZipUrl ..."
Invoke-WebRequest -Uri $ZipUrl -OutFile $Zip
Expand-Archive -Path $Zip -DestinationPath $Tmp -Force
$Installer = Get-ChildItem -Path $Tmp -Recurse -Filter Install-Clevos.ps1 | Select-Object -First 1
if (-not $Installer) { throw "Install-Clevos.ps1 not found in zip" }
& powershell -ExecutionPolicy Bypass -File $Installer.FullName
