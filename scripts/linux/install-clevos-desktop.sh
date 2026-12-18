#!/usr/bin/env bash
# curl -fsSL …/install-clevos-desktop.sh | bash
set -euo pipefail
CLEVOS_URL="${CLEVOS_URL:-https://clevos.app/}"
INSTALL_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/clevos"
BIN_DIR="${XDG_BIN_HOME:-$HOME/.local/bin}"
AUTOSTART="${XDG_CONFIG_HOME:-$HOME/.config}/autostart"
BASE="${CLEVOS_INSTALL_BASE:-https://github.com/paradigm-threat/clevos/releases/latest/download}"

mkdir -p "$INSTALL_DIR" "$BIN_DIR" "$AUTOSTART"

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
if [[ -x "$SCRIPT_DIR/../../target/release/clevos-tray" ]]; then
  cp -f "$SCRIPT_DIR/../../target/release/clevos-tray" "$INSTALL_DIR/clevos-tray"
elif command -v curl >/dev/null; then
  # Prefer arch-specific name; fall back to release asset "clevos-tray"
  tmp="$(mktemp)"
  if curl -fsSL "$BASE/clevos-tray-linux-x86_64" -o "$tmp" \
    || curl -fsSL "$BASE/clevos-tray" -o "$tmp"; then
    if [[ -s "$tmp" ]]; then
      mv -f "$tmp" "$INSTALL_DIR/clevos-tray"
      chmod +x "$INSTALL_DIR/clevos-tray"
    else
      rm -f "$tmp"
    fi
  else
    rm -f "$tmp"
  fi
fi
if [[ -f "$SCRIPT_DIR/../../version.json" ]]; then
  cp -f "$SCRIPT_DIR/../../version.json" "$INSTALL_DIR/version.json"
elif command -v curl >/dev/null; then
  curl -fsSL "$BASE/version.json" -o "$INSTALL_DIR/version.json" || true
fi

cat > "$INSTALL_DIR/start-clevos.sh" <<EOF
#!/usr/bin/env bash
# OS integration: app mode (host bridge + Exit) via a clevos-host/1 user-agent token in a
# dedicated profile. A plain browser tab on clevos.app never gets it. CLEVOS_HOST_MODE=0 opts out.
URL="\${CLEVOS_URL:-$CLEVOS_URL}"
HOST_MODE="\${CLEVOS_HOST_MODE:-1}"
for b in google-chrome google-chrome-stable chromium chromium-browser microsoft-edge; do
  if command -v "\$b" >/dev/null 2>&1; then
    if [[ "\$HOST_MODE" == "1" ]]; then
      major="\$("\$b" --version 2>/dev/null | grep -oE '[0-9]+\.[0-9.]+' | head -1 | cut -d. -f1)"
      name="\$b"; [[ "\$name" == chromium-browser ]] && name=chromium
      if [[ -x "/snap/bin/\$name" ]]; then dir="\$HOME/snap/\$name/common/clevos-profile"
      else dir="$INSTALL_DIR/browser/\$name"; fi
      mkdir -p "\$dir"
      edg=""; [[ "\$b" == *edge* ]] && edg=" Edg/\${major:-131}.0.0.0"
      exec "\$b" --user-data-dir="\$dir" \\
        --user-agent="Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/\${major:-131}.0.0.0 Safari/537.36\$edg clevos-host/1" \\
        --app="\$URL"
    fi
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
Exec=$( [[ -x $INSTALL_DIR/clevos-tray ]] && echo "env CLEVOS_HOST_MODE=1 $INSTALL_DIR/clevos-tray --url $CLEVOS_URL" || echo "$INSTALL_DIR/start-clevos.sh" )
X-GNOME-Autostart-enabled=true
EOF

# Native components (pinned clevertree-components: Music, Chat, clevertree:// scheme).
# CLEVOS_COMPONENTS=0 skips; CLEVOS_COMPONENTS_AUTOSTART=1 starts Music at login.
# Failures never block the shell install.
if [[ "${CLEVOS_COMPONENTS:-1}" != "0" ]]; then
  CT_SCRIPT="$SCRIPT_DIR/../install-clevertree-components.sh"
  if [[ ! -f "$CT_SCRIPT" ]]; then
    CT_SCRIPT="$(mktemp)"
    curl -fsSL "$BASE/install-clevertree-components.sh" -o "$CT_SCRIPT" || CT_SCRIPT=""
  fi
  if [[ -n "$CT_SCRIPT" ]]; then
    CLEVOS_INSTALL_BASE="$BASE" bash "$CT_SCRIPT" || echo "warn: native components were not installed" >&2
  fi
fi

# Launch-time forge update check (background)
if [[ -x "$INSTALL_DIR/clevos-tray" ]]; then
  CLEVOS_HOST_MODE=1 "$INSTALL_DIR/clevos-tray" --url "$CLEVOS_URL" &
else
  "$INSTALL_DIR/start-clevos.sh" &
fi

echo "clevos installed. Run: clevos   (or $INSTALL_DIR/start-clevos.sh)"
echo "URL=$CLEVOS_URL"
