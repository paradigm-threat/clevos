#!/usr/bin/env bash
# curl -fsSL …/install-clevos-desktop.sh | bash   (macOS)
set -euo pipefail
CLEVOS_URL="${CLEVOS_URL:-https://clevos.app/}"
INSTALL_DIR="$HOME/Library/Application Support/clevos"
LAUNCH_AGENTS="$HOME/Library/LaunchAgents"
BASE="${CLEVOS_INSTALL_BASE:-https://github.com/paradigm-threat/clevos/releases/latest/download}"

mkdir -p "$INSTALL_DIR" "$LAUNCH_AGENTS"

cat > "$INSTALL_DIR/start-clevos.sh" <<EOF
#!/usr/bin/env bash
URL="\${CLEVOS_URL:-$CLEVOS_URL}"
CHROME="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
EDGE="/Applications/Microsoft Edge.app/Contents/MacOS/Microsoft Edge"
if [[ -x "\$CHROME" ]]; then exec "\$CHROME" --app="\$URL"; fi
if [[ -x "\$EDGE" ]]; then exec "\$EDGE" --app="\$URL"; fi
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
