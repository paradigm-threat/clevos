#!/usr/bin/env bash
# curl -fsSL …/install-clevos-desktop.sh | bash
set -euo pipefail
CLEVOS_URL="${CLEVOS_URL:-https://clevos.app/}"
INSTALL_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/clevos"
BIN_DIR="${XDG_BIN_HOME:-$HOME/.local/bin}"
AUTOSTART="${XDG_CONFIG_HOME:-$HOME/.config}/autostart"
BASE="${CLEVOS_INSTALL_BASE:-https://github.com/paradigm-threat/clevos/releases/latest/download}"

mkdir -p "$INSTALL_DIR" "$BIN_DIR" "$AUTOSTART"

if [[ -x "$(dirname "$0")/../../target/release/clevos-tray" ]]; then
  cp -f "$(dirname "$0")/../../target/release/clevos-tray" "$INSTALL_DIR/clevos-tray"
elif command -v curl >/dev/null; then
  curl -fsSL "$BASE/clevos-tray-linux-x86_64" -o "$INSTALL_DIR/clevos-tray" || true
  chmod +x "$INSTALL_DIR/clevos-tray" 2>/dev/null || true
fi

cat > "$INSTALL_DIR/start-clevos.sh" <<EOF
#!/usr/bin/env bash
URL="\${CLEVOS_URL:-$CLEVOS_URL}"
for b in google-chrome google-chrome-stable chromium chromium-browser microsoft-edge; do
  if command -v "\$b" >/dev/null 2>&1; then
    exec "\$b" --app="\$URL"
  fi
done
exec xdg-open "\$URL"
EOF
chmod +x "$INSTALL_DIR/start-clevos.sh"
ln -sfn "$INSTALL_DIR/start-clevos.sh" "$BIN_DIR/clevos"

cat > "$HOME/.local/share/applications/clevos.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=clevos
Comment=clevos desktop shell
Exec=$INSTALL_DIR/start-clevos.sh
Icon=applications-internet
Terminal=false
Categories=Network;
EOF

cat > "$AUTOSTART/clevos.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=clevos
Exec=$( [[ -x $INSTALL_DIR/clevos-tray ]] && echo "$INSTALL_DIR/clevos-tray --url $CLEVOS_URL" || echo "$INSTALL_DIR/start-clevos.sh" )
X-GNOME-Autostart-enabled=true
EOF

# Launch-time forge update check (background)
if [[ -x "$INSTALL_DIR/clevos-tray" ]]; then
  "$INSTALL_DIR/clevos-tray" --url "$CLEVOS_URL" &
else
  "$INSTALL_DIR/start-clevos.sh" &
fi

echo "clevos installed. Run: clevos   (or $INSTALL_DIR/start-clevos.sh)"
echo "URL=$CLEVOS_URL"
