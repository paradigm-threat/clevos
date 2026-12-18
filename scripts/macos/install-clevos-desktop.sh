#!/usr/bin/env bash
# curl -fsSL …/install-clevos-desktop.sh | bash   (macOS; release asset install-clevos-desktop-macos.sh)
set -euo pipefail
CLEVOS_URL="${CLEVOS_URL:-https://clevos.app/}"
INSTALL_DIR="$HOME/Library/Application Support/clevos"
LAUNCH_AGENTS="$HOME/Library/LaunchAgents"
BASE="${CLEVOS_INSTALL_BASE:-https://github.com/paradigm-threat/clevos/releases/latest/download}"

mkdir -p "$INSTALL_DIR" "$LAUNCH_AGENTS"

cat > "$INSTALL_DIR/start-clevos.sh" <<EOF
#!/usr/bin/env bash
# OS integration: app mode (host bridge + Exit) via a clevos-host/1 user-agent token in a
# dedicated profile. A plain browser tab on clevos.app never gets it. CLEVOS_HOST_MODE=0 opts out.
URL="\${CLEVOS_URL:-$CLEVOS_URL}"
HOST_MODE="\${CLEVOS_HOST_MODE:-1}"
CHROME="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
EDGE="/Applications/Microsoft Edge.app/Contents/MacOS/Microsoft Edge"
run() {
  local bin="\$1" name="\$2" edg="" major
  if [[ "\$HOST_MODE" != "1" ]]; then exec "\$bin" --app="\$URL"; fi
  major="\$("\$bin" --version 2>/dev/null | grep -oE '[0-9]+\.[0-9.]+' | head -1 | cut -d. -f1)"
  [[ "\$name" == edge ]] && edg=" Edg/\${major:-131}.0.0.0"
  mkdir -p "$INSTALL_DIR/browser/\$name"
  exec "\$bin" --user-data-dir="$INSTALL_DIR/browser/\$name" \\
    --user-agent="Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/\${major:-131}.0.0.0 Safari/537.36\$edg clevos-host/1" \\
    --app="\$URL"
}
if [[ -x "\$CHROME" ]]; then run "\$CHROME" chrome; fi
if [[ -x "\$EDGE" ]]; then run "\$EDGE" edge; fi
exec open "\$URL"
EOF
chmod +x "$INSTALL_DIR/start-clevos.sh"

# Optional tray binary from Releases
if command -v curl >/dev/null; then
  curl -fsSL "$BASE/clevos-tray-macos-universal" -o "$INSTALL_DIR/clevos-tray" 2>/dev/null || true
  chmod +x "$INSTALL_DIR/clevos-tray" 2>/dev/null || true
fi

PLIST="$LAUNCH_AGENTS/app.clevos.tray.plist"
if [[ -x "$INSTALL_DIR/clevos-tray" ]]; then
  PROG="$INSTALL_DIR/clevos-tray"
  ARGS="<string>--url</string><string>$CLEVOS_URL</string>"
else
  PROG="$INSTALL_DIR/start-clevos.sh"
  ARGS=""
fi

cat > "$PLIST" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>app.clevos.tray</string>
  <key>ProgramArguments</key><array>
    <string>$PROG</string>
    $ARGS
  </array>
  <key>EnvironmentVariables</key><dict>
    <key>CLEVOS_HOST_MODE</key><string>1</string>
  </dict>
  <key>RunAtLoad</key><true/>
</dict></plist>
EOF

launchctl unload "$PLIST" 2>/dev/null || true
launchctl load "$PLIST" 2>/dev/null || true

# Native components (pinned clevertree-components: Music, Chat, clevertree:// scheme).
# CLEVOS_COMPONENTS=0 skips; failures never block the shell install.
if [[ "${CLEVOS_COMPONENTS:-1}" != "0" ]]; then
  CT_SCRIPT="$(cd "$(dirname "$0")" 2>/dev/null && pwd)/../install-clevertree-components.sh"
  if [[ ! -f "$CT_SCRIPT" ]]; then
    CT_SCRIPT="$(mktemp)"
    curl -fsSL "$BASE/install-clevertree-components.sh" -o "$CT_SCRIPT" || CT_SCRIPT=""
  fi
  if [[ -n "$CT_SCRIPT" ]]; then
    CLEVOS_INSTALL_BASE="$BASE" bash "$CT_SCRIPT" || echo "warn: native components were not installed" >&2
  fi
fi

"$INSTALL_DIR/start-clevos.sh" &

echo "clevos macOS install complete → $INSTALL_DIR"
echo "Autostart: $PLIST"
echo "Ready for Mac hardware test when tray binary is on Releases."
