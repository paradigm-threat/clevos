# Forge-only update check (GitHub + GitLab clevos Releases). Shows a balloon if newer.
$ErrorActionPreference = "SilentlyContinue"
$Here = Split-Path -Parent $MyInvocation.MyCommand.Path
$LocalVersion = "0.1.0"
$VerFile = Join-Path $Here "version.json"
if (Test-Path $VerFile) {
  try {
    $vj = Get-Content $VerFile -Raw | ConvertFrom-Json
    if ($vj.version) { $LocalVersion = [string]$vj.version }
  } catch {}
}
$Gh = "https://api.github.com/repos/paradigm-threat/clevos/releases/latest"
$Gl = "https://gitlab.com/api/v4/projects/clevertree%2Fclevos/releases"

function Parse-Ver([string]$t) {
  $t = $t.Trim().TrimStart("v")
  try { return [version]$t } catch { return $null }
}

$best = $null
$bestPage = $null
$bestSrc = $null
$local = Parse-Ver $LocalVersion

try {
  $r = Invoke-RestMethod -Headers @{ "User-Agent" = "clevos-tray/$LocalVersion" } -Uri $Gh
  $rv = Parse-Ver $r.tag_name
  if ($rv -and $local -and $rv -gt $local) {
    $best = $rv; $bestPage = $r.html_url; $bestSrc = "GitHub"
  }
} catch {}

try {
  $list = Invoke-RestMethod -Headers @{ "User-Agent" = "clevos-tray/$LocalVersion" } -Uri $Gl
  if ($list -and $list.Count -gt 0) {
    $rv = Parse-Ver $list[0].tag_name
    if ($rv -and $local -and $rv -gt $local) {
      if (-not $best -or $rv -gt $best) {
        $best = $rv
        $bestPage = "https://gitlab.com/clevertree/clevos/-/releases"
        $bestSrc = "GitLab"
      }
    }
  }
} catch {}

if ($best) {
  try {
    Add-Type -AssemblyName System.Windows.Forms
    Add-Type -AssemblyName System.Drawing
    $ni = New-Object System.Windows.Forms.NotifyIcon
    $ni.Icon = [System.Drawing.SystemIcons]::Information
    $ni.Visible = $true
    $ni.Text = "clevos"
    $ni.BalloonTipTitle = "clevos update available"
    $ni.BalloonTipText = "Version $best on $bestSrc. Open $bestPage"
    $ni.ShowBalloonTip(12000)
    Start-Sleep -Seconds 13
    $ni.Dispose()
  } catch {
    # Fallback: console / msg if toast APIs unavailable
    Write-Host "clevos update available: $best ($bestSrc) — $bestPage"
  }
}
