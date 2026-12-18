# Open clevos in Edge/Chrome app mode: dedicated profile + clevos-host/1 user agent.
# The user-agent token is the page's only signal for host bridge / Exit chrome; a
# plain browser tab on clevos.app never carries it. Used by Start-Clevos.cmd when
# CLEVOS_HOST_MODE=1 and clevos-tray.exe is absent (the tray applies the same flags).
param(
  [string]$Url = "https://clevos.app/",
  [switch]$Fullscreen
)

$Browsers = @(
  @{ Exe = "msedge"; Beacon = "HKCU:\Software\Microsoft\Edge\BLBeacon"; Edge = $true },
  @{ Exe = "chrome"; Beacon = "HKCU:\Software\Google\Chrome\BLBeacon"; Edge = $false }
)

foreach ($b in $Browsers) {
  $major = "131"
  try {
    $ver = (Get-ItemProperty -Path $b.Beacon -ErrorAction Stop).version
    if ($ver) { $major = ($ver -split '\.')[0] }
  } catch {}
  $edg = if ($b.Edge) { " Edg/$major.0.0.0" } else { "" }
  $ua = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/$major.0.0.0 Safari/537.36$edg clevos-host/1"
  # --user-agent only applies to a fresh browser process, hence the dedicated profile.
  $dir = Join-Path $env:LOCALAPPDATA ("clevos\browser\" + $b.Exe)
  New-Item -ItemType Directory -Force -Path $dir | Out-Null
  # Windows PowerShell joins ArgumentList with spaces, so quote values that contain them.
  $argv = @("--user-data-dir=`"$dir`"", "--user-agent=`"$ua`"", "--app=`"$Url`"")
  if ($Fullscreen) { $argv += "--start-fullscreen" }
  try {
    Start-Process -FilePath $b.Exe -ArgumentList $argv -ErrorAction Stop
    exit 0
  } catch {}
}

Start-Process $Url
