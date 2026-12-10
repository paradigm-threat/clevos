#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DIST="$ROOT/dist"
STAGING="$DIST/clevos-windows-w3"
mkdir -p "$STAGING"
cp -f "$ROOT/scripts/windows/"*.cmd "$ROOT/scripts/windows/"*.ps1 "$STAGING/"
cp -f "$ROOT/version.json" "$STAGING/"
cp -f "$ROOT/components.version.json" "$STAGING/"
cp -f "$ROOT/assets/tray-icon.png" "$STAGING/" 2>/dev/null || true
# Windows .exe from CI env or local cross/native build
if [[ -n "${CLEVOS_WIN_EXE:-}" && -f "$CLEVOS_WIN_EXE" ]]; then
  cp -f "$CLEVOS_WIN_EXE" "$STAGING/clevos-tray.exe"
elif [[ -f "$ROOT/target/x86_64-pc-windows-gnu/release/clevos-tray.exe" ]]; then
  cp -f "$ROOT/target/x86_64-pc-windows-gnu/release/clevos-tray.exe" "$STAGING/clevos-tray.exe"
elif [[ -f "$ROOT/target/release/clevos-tray.exe" ]]; then
  cp -f "$ROOT/target/release/clevos-tray.exe" "$STAGING/clevos-tray.exe"
fi
cat > "$STAGING/README.txt" <<'EOF'
clevos Windows W3.1 — Steam-style fullscreen
============================================
1. Right-click Install-Clevos.ps1 → Run with PowerShell
   (or: powershell -ExecutionPolicy Bypass -File .\Install-Clevos.ps1)
   Windowed:  ... Install-Clevos.ps1 -Windowed
2. Edge/Chrome opens https://clevos.app/ with --app= and --start-fullscreen
   (Explorer stays underneath — Alt+Tab / tray Quit to leave)
3. Startup shortcut installs automatically
4. Tray (if clevos-tray.exe present): Open fullscreen / windowed,
   Enter/Leave receiver mode (needs local gateway MCP), updates
5. Exit fullscreen: F11 or Alt+F4; CLEVOS_FULLSCREEN=0 for windowed default
6. Restore-ClevosExplorer.cmd — only if you later change Winlogon Shell (W1 lab)
7. Uninstall-Clevos.ps1 — remove Startup/Start Menu + %LOCALAPPDATA%\clevos
8. Native components (Clevertree Music + Chat, clevertree:// links) install from the
   release pinned in components.version.json; skip with -NoComponents

Forge updates: GitHub + GitLab paradigm-threat/clevos and clevertree/clevos only.
One-liner:
  irm https://github.com/paradigm-threat/clevos/releases/latest/download/install.ps1 | iex

LAN share: \\nobiserv.local\Public\Relay\clevos-windows\
EOF

DATE="$(date +%Y%m%d)"
OUT="$DIST/clevos-windows-w3-${DATE}.zip"
rm -f "$OUT" "$DIST/clevos-windows-w3.zip"
if command -v zip >/dev/null 2>&1; then
  ( cd "$DIST" && zip -r "clevos-windows-w3-${DATE}.zip" clevos-windows-w3 )
elif command -v powershell.exe >/dev/null 2>&1 || command -v powershell >/dev/null 2>&1; then
  PS="${POWERSHELL:-}"
  if [[ -z "$PS" ]]; then
    if command -v powershell.exe >/dev/null 2>&1; then PS=powershell.exe; else PS=powershell; fi
  fi
  # GitHub windows-latest: Compress-Archive when zip(1) is absent
  "$PS" -NoProfile -Command \
    "Compress-Archive -Path '$STAGING' -DestinationPath '$OUT' -Force"
else
  echo "error: need zip(1) or PowerShell Compress-Archive" >&2
  exit 1
fi
cp -f "$OUT" "$DIST/clevos-windows-w3.zip"
# Confirm tray exe landed when requested
if [[ -n "${CLEVOS_WIN_EXE:-}" ]] && ! unzip -l "$DIST/clevos-windows-w3.zip" 2>/dev/null | grep -q 'clevos-tray\.exe'; then
  # PowerShell zips may nest differently — re-check via find in staging
  if [[ ! -f "$STAGING/clevos-tray.exe" ]]; then
    echo "error: CLEVOS_WIN_EXE set but clevos-tray.exe missing from package" >&2
    exit 1
  fi
fi
echo "Wrote $DIST/clevos-windows-w3.zip"
