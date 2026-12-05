#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DIST="$ROOT/dist"
STAGING="$DIST/clevos-windows-w3"
mkdir -p "$STAGING"
cp -f "$ROOT/scripts/windows/"*.cmd "$ROOT/scripts/windows/"*.ps1 "$STAGING/"
cp -f "$ROOT/version.json" "$STAGING/"
cp -f "$ROOT/assets/tray-icon.png" "$STAGING/" 2>/dev/null || true
# Windows .exe comes from CI; include Linux note
if [[ -f "$ROOT/target/x86_64-pc-windows-gnu/release/clevos-tray.exe" ]]; then
  cp -f "$ROOT/target/x86_64-pc-windows-gnu/release/clevos-tray.exe" "$STAGING/"
fi
cat > "$STAGING/README.txt" <<'EOF'
clevos Windows W3 package
=========================
1. Right-click Install-Clevos.ps1 → Run with PowerShell
   (or: powershell -ExecutionPolicy Bypass -File Install-Clevos.ps1)
2. Edge/Chrome opens https://clevos.app/ in --app mode
3. Startup shortcut installs automatically
4. Restore-ClevosExplorer.cmd — break-glass if you later change Winlogon Shell

Forge updates: Check-ClevosUpdate.ps1 / clevos-tray.exe query GitHub+GitLab only.
One-liner (after Release assets exist):
  irm https://github.com/paradigm-threat/clevos/releases/latest/download/install.ps1 | iex
EOF
DATE="$(date +%Y%m%d)"
( cd "$DIST" && rm -f "clevos-windows-w3-${DATE}.zip" clevos-windows-w3.zip \
  && zip -r "clevos-windows-w3-${DATE}.zip" clevos-windows-w3 \
  && cp -f "clevos-windows-w3-${DATE}.zip" clevos-windows-w3.zip )
echo "Wrote $DIST/clevos-windows-w3.zip"
