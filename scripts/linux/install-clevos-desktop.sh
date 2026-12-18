#!/usr/bin/env bash
# Profile C Ubuntu installer (forge one-liner).
# curl -fsSL …/install-clevos-desktop.sh | bash
#
# Matches relay/clevos Profile C: fullscreen Chromium --app= in app mode + host bridge :8765.
# GNOME stays underneath. Exit: Exit to Ubuntu (app mode only) / Super / Alt+F4.
set -euo pipefail
CLEVOS_URL="${CLEVOS_URL:-${RELAY_WEB_URL:-https://clevos.app/}}"
RELAY_WEB_URL="${RELAY_WEB_URL:-$CLEVOS_URL}"
INSTALL_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/clevos"
BIN_DIR="${XDG_BIN_HOME:-$HOME/.local/bin}"
AUTOSTART="${XDG_CONFIG_HOME:-$HOME/.config}/autostart"
SYSTEMD_USER="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"
APPS="${XDG_DATA_HOME:-$HOME/.local/share}/applications"
BASE="${CLEVOS_INSTALL_BASE:-https://github.com/paradigm-threat/clevos/releases/latest/download}"
BRIDGE_PORT="${CLEVOS_BRIDGE_PORT:-8765}"
FULLSCREEN="${CLEVOS_FULLSCREEN:-1}"

mkdir -p "$INSTALL_DIR" "$BIN_DIR" "$APPS" "$SYSTEMD_USER"

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

# --- tray (optional companion) ---
if [[ -x "$SCRIPT_DIR/../../target/release/clevos-tray" ]]; then
  cp -f "$SCRIPT_DIR/../../target/release/clevos-tray" "$INSTALL_DIR/clevos-tray"
elif command -v curl >/dev/null; then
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

# --- Profile C host bridge, open script and tray menu hook ---
# Canonical copies live in relay/clevos (scripts/ and the clevos-home tip); the ones beside
# this installer are vendored for releases. A sibling relay checkout wins when present.
RELAY_CLEVOS="$SCRIPT_DIR/../../../relay/clevos"

# install_one <name> <dest> <mode> <candidate>...: first existing candidate, else release asset.
install_one() {
  local name="$1" dest="$2" mode="$3" c
  shift 3
  for c in "$@"; do
    if [[ -f "$c" ]]; then
      install -D -m "$mode" "$c" "$dest"
      return 0
    fi
  done
  local tmp
  tmp="$(mktemp)"
  if curl -fsSL "$BASE/$name" -o "$tmp" && [[ -s "$tmp" ]]; then
    install -D -m "$mode" "$tmp" "$dest"
    rm -f "$tmp"
    return 0
  fi
  rm -f "$tmp"
  return 1
}

install_one clevos-host-bridge.py "$INSTALL_DIR/clevos-host-bridge.py" 755 \
  "$RELAY_CLEVOS/scripts/clevos-host-bridge.py" "$SCRIPT_DIR/clevos-host-bridge.py" \
  || echo "warn: host bridge not installed (Ubuntu app launcher will be empty)" >&2
install_one clevos-ubuntu-open.sh "$INSTALL_DIR/clevos-ubuntu-open.sh" 755 \
  "$RELAY_CLEVOS/scripts/clevos-ubuntu-open.sh" "$SCRIPT_DIR/clevos-ubuntu-open.sh" \
  || { echo "error: clevos-ubuntu-open.sh not found locally or at $BASE" >&2; exit 1; }
# Tray menu hook: served by the tip itself, so a fresh copy always matches the live shell.
install_one tray-menu.mjs "$INSTALL_DIR/hooks/tray-menu.mjs" 644 \
  "$RELAY_CLEVOS/tips/clevos-home/hooks/client/tray-menu.mjs" \
  || curl -fsSL --create-dirs "${RELAY_WEB_URL%/}/hooks/client/tray-menu.mjs" -o "$INSTALL_DIR/hooks/tray-menu.mjs" \
  || echo "warn: tray menu hook not installed (tray shows its built-in menu)" >&2

# App mode (host bridge chip, Exit to Ubuntu) is an OS-integration feature: the open script
# reads this and gives the browser a dedicated profile with a clevos-host/1 user agent.
# CLEVOS_HOST_MODE=0 at install time keeps launches as plain web tabs.
echo "CLEVOS_HOST_MODE=${CLEVOS_HOST_MODE:-1}" > "$INSTALL_DIR/clevos.env"

# Thin start wrapper (env defaults baked for this install)
cat > "$INSTALL_DIR/start-clevos.sh" <<EOF
#!/usr/bin/env bash
export RELAY_WEB_URL="\${RELAY_WEB_URL:-$RELAY_WEB_URL}"
export CLEVOS_URL="\${CLEVOS_URL:-\$RELAY_WEB_URL}"
export CLEVOS_FULLSCREEN="\${CLEVOS_FULLSCREEN:-$FULLSCREEN}"
export CLEVOS_BRIDGE_PORT="\${CLEVOS_BRIDGE_PORT:-$BRIDGE_PORT}"
exec "$INSTALL_DIR/clevos-ubuntu-open.sh"
EOF
chmod +x "$INSTALL_DIR/start-clevos.sh"

ln -sfn "$INSTALL_DIR/start-clevos.sh" "$BIN_DIR/clevos"
ln -sfn "$INSTALL_DIR/clevos-ubuntu-open.sh" "$BIN_DIR/clevos-ubuntu-open"
if [[ -f "$INSTALL_DIR/clevos-host-bridge.py" ]]; then
  ln -sfn "$INSTALL_DIR/clevos-host-bridge.py" "$BIN_DIR/clevos-host-bridge"
fi

cat > "$APPS/clevos.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=clevos
Comment=ClevOS — fullscreen shell on Ubuntu (Profile C; GNOME stays underneath)
Exec=$INSTALL_DIR/start-clevos.sh
Icon=applications-internet
Terminal=false
Categories=Network;System;Utility;
Keywords=clevos;relay;cleverscript;shell;
StartupNotify=true
EOF
cp "$APPS/clevos.desktop" "$APPS/clevos-web-fullscreen.desktop"
update-desktop-database "$APPS" 2>/dev/null || true

# systemd user unit for host bridge
if [[ -f "$INSTALL_DIR/clevos-host-bridge.py" ]]; then
  cat >"$SYSTEMD_USER/clevos-host-bridge.service" <<EOF
[Unit]
Description=clevos host bridge (list/launch Ubuntu apps for Profile C)
After=graphical-session.target

[Service]
Type=simple
ExecStart=$INSTALL_DIR/clevos-host-bridge.py --port $BRIDGE_PORT
Restart=on-failure
RestartSec=2
Environment=CLEVOS_BRIDGE_PORT=$BRIDGE_PORT

[Install]
WantedBy=default.target
EOF
  systemctl --user daemon-reload 2>/dev/null || true
  systemctl --user enable --now clevos-host-bridge.service 2>/dev/null || {
    echo "warn: systemctl --user unavailable; bridge starts with clevos-ubuntu-open" >&2
    if ! curl -fsS --max-time 1 "http://127.0.0.1:${BRIDGE_PORT}/health" >/dev/null 2>&1; then
      nohup "$INSTALL_DIR/clevos-host-bridge.py" --port "$BRIDGE_PORT" >>"$INSTALL_DIR/bridge.log" 2>&1 &
      echo $! >"$INSTALL_DIR/bridge.pid"
    fi
  }
fi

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

# Autostart is opt-in (Profile C: CLEVOS_AUTOSTART=1)
if [[ "${CLEVOS_AUTOSTART:-0}" == "1" ]]; then
  mkdir -p "$AUTOSTART"
  if [[ -x "$INSTALL_DIR/clevos-tray" ]]; then
    cat > "$AUTOSTART/clevos.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=clevos
Exec=env CLEVOS_HOST_MODE=1 $INSTALL_DIR/clevos-tray --url $RELAY_WEB_URL
X-GNOME-Autostart-enabled=true
EOF
  else
    cp "$APPS/clevos.desktop" "$AUTOSTART/clevos.desktop"
  fi
  echo "Autostart installed (CLEVOS_AUTOSTART=1)"
else
  # Remove prior always-on autostart from older forge installers
  rm -f "$AUTOSTART/clevos.desktop"
fi

echo "clevos Profile C installed."
echo "  Open:     clevos   or   clevos-ubuntu-open   or   gtk-launch clevos"
echo "  Bridge:   http://127.0.0.1:${BRIDGE_PORT}/health"
echo "  URL:      $RELAY_WEB_URL"
echo "  Windowed: CLEVOS_FULLSCREEN=0 clevos"
echo "  Autostart: CLEVOS_AUTOSTART=1 (re-run installer)"
echo "Smoke: curl -fsS http://127.0.0.1:${BRIDGE_PORT}/health"
