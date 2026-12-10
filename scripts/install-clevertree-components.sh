#!/usr/bin/env bash
# Install the pinned clevertree-components release (native Music + Chat) for this user.
# Linux and macOS; called by scripts/{linux,macos}/install-clevos-desktop.sh.
#
#   bash install-clevertree-components.sh [--uninstall]
#
# Pin: components.version.json (schema clevertree-components.version.v1) from
#   $CLEVERTREE_COMPONENTS_PIN (path or URL), else the repo root next to this script,
#   else $CLEVOS_INSTALL_BASE/components.version.json.
# Every download is checked against the pinned sha256; a mismatch aborts the install.
#
# Linux: bundle → $XDG_DATA_HOME/clevos/components/<version> (+ `current` link),
#   binaries linked into ~/.local/bin, `clevertree-music --register-scheme` writes the
#   x-scheme-handler/clevertree .desktop entry and runs xdg-mime; Chat gets a menu entry.
# macOS: each .dmg's app → ~/Applications, registered with LaunchServices (Music's
#   Info.plist declares clevertree://).
#
# Env: CLEVOS_COMPONENTS_AUTOSTART=1  start Clevertree Music at login (bar + tray icon)
#      CLEVERTREE_COMPONENTS_REQUIRED=1  fail instead of skipping when nothing is pinned
#      CLEVERTREE_COMPONENTS_DRY_RUN=1   download + verify only (no install)
set -euo pipefail

BASE="${CLEVOS_INSTALL_BASE:-https://github.com/paradigm-threat/clevos/releases/latest/download}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" 2>/dev/null && pwd)" || SCRIPT_DIR="$PWD"
AUTOSTART="${CLEVOS_COMPONENTS_AUTOSTART:-0}"
REQUIRED="${CLEVERTREE_COMPONENTS_REQUIRED:-0}"
DRY="${CLEVERTREE_COMPONENTS_DRY_RUN:-0}"
OS="${CLEVERTREE_COMPONENTS_OS:-$(uname -s)}"
APPS=(clevertree-music clevertree-chat)

log() { echo "clevertree-components: $*"; }
die() { echo "clevertree-components: error: $*" >&2; exit 1; }
skip() {
  if [[ "$REQUIRED" == "1" ]]; then die "$*"; fi
  log "skipped: $*"
  exit 0
}

fetch() { # url dest  (file:// works too, for local testing)
  curl -fsSL --retry 3 --proto '=https,file' -o "$2" "$1"
}

sha256_of() {
  if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1" | cut -d' ' -f1; else shasum -a 256 "$1" | cut -d' ' -f1; fi
}

# json_get <file> <dot.path>  → string value, empty when missing. python3, then plutil (macOS), then jq.
json_get() {
  if command -v python3 >/dev/null 2>&1; then
    python3 - "$1" "$2" <<'PY'
import json, sys
v = json.load(open(sys.argv[1]))
for k in sys.argv[2].split("."):
    v = v.get(k) if isinstance(v, dict) else None
    if v is None:
        break
print("" if v is None or isinstance(v, (dict, list)) else v)
PY
  elif command -v plutil >/dev/null 2>&1; then
    plutil -extract "$2" raw -o - "$1" 2>/dev/null || true
  elif command -v jq >/dev/null 2>&1; then
    jq -r --arg p "$2" 'getpath($p | split(".")) // "" | strings' "$1"
  else
    die "need python3, plutil or jq to read the pin"
  fi
}

uninstall() {
  if [[ "$OS" == Darwin ]]; then
    rm -rf "$HOME/Applications/Clevertree Music.app" "$HOME/Applications/Clevertree Chat.app"
    launchctl unload "$HOME/Library/LaunchAgents/chat.clevertree.ct-music.plist" 2>/dev/null || true
    rm -f "$HOME/Library/LaunchAgents/chat.clevertree.ct-music.plist"
  else
    local data="${XDG_DATA_HOME:-$HOME/.local/share}" cfg="${XDG_CONFIG_HOME:-$HOME/.config}"
    local bin="${XDG_BIN_HOME:-$HOME/.local/bin}"
    rm -rf "$data/clevos/components"
    rm -f "$bin/clevertree-music" "$bin/clevertree-chat" \
      "$data/applications/chat.clevertree.ct-music.desktop" "$data/applications/chat.clevertree.ct-chat.desktop" \
      "$data/icons/hicolor/512x512/apps/clevertree-music.png" "$data/icons/hicolor/512x512/apps/clevertree-chat.png" \
      "$cfg/autostart/chat.clevertree.ct-music.desktop"
    [[ -f "$cfg/mimeapps.list" ]] && sed -i '/^x-scheme-handler\/clevertree=/d' "$cfg/mimeapps.list"
    update-desktop-database "$data/applications" 2>/dev/null || true
  fi
  log "removed"
}

if [[ "${1:-}" == "--uninstall" ]]; then uninstall; exit 0; fi

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# --- pin ---
PIN="$TMP/components.version.json"
src="${CLEVERTREE_COMPONENTS_PIN:-}"
if [[ -z "$src" && -f "$SCRIPT_DIR/../components.version.json" ]]; then src="$SCRIPT_DIR/../components.version.json"; fi
if [[ -z "$src" ]]; then src="$BASE/components.version.json"; fi
case "$src" in
  http://* | https://* | file://*) fetch "$src" "$PIN" || skip "no pin at $src" ;;
  *) cp "$src" "$PIN" ;;
esac
[[ "$(json_get "$PIN" schema)" == clevertree-components.version.v1 ]] || die "unexpected pin schema in $src"
VERSION="$(json_get "$PIN" version)"
log "pinned $VERSION ($(json_get "$PIN" tag))"

# fetch_asset <dot.path of asset> <dest>: download and verify sha256.
fetch_asset() {
  local url sha got
  url="$(json_get "$PIN" "$1.url")"
  sha="$(json_get "$PIN" "$1.sha256")"
  [[ -n "$url" && -n "$sha" ]] || skip "$1 is not in the pin (status: $(json_get "$PIN" status))"
  log "downloading $url"
  fetch "$url" "$2" || die "download failed: $url"
  got="$(sha256_of "$2")"
  [[ "$got" == "$sha" ]] || die "sha256 mismatch for $url (want $sha, got $got)"
}

install_linux() {
  local data="${XDG_DATA_HOME:-$HOME/.local/share}" cfg="${XDG_CONFIG_HOME:-$HOME/.config}"
  local bin="${XDG_BIN_HOME:-$HOME/.local/bin}"
  local root="$data/clevos/components" apps="$data/applications"
  local icons="$data/icons/hicolor/512x512/apps"

  fetch_asset platforms.linux-x86_64.bundle "$TMP/bundle.tar.gz"
  [[ "$DRY" == "1" ]] && { log "dry run: verified $TMP/bundle.tar.gz"; return; }

  mkdir -p "$root/$VERSION" "$bin" "$apps" "$icons"
  tar -xzf "$TMP/bundle.tar.gz" -C "$root/$VERSION" --strip-components=1
  ln -sfn "$VERSION" "$root/current"
  for old in "$root"/*/; do
    old="${old%/}"
    [[ "$(basename "$old")" == "$VERSION" || -L "$old" ]] || rm -rf "$old"
  done
  for b in "${APPS[@]}"; do
    ln -sfn "$root/current/bin/$b" "$bin/$b"
    cp -f "$root/current/share/icons/hicolor/512x512/apps/$b.png" "$icons/$b.png"
  done

  # Music owns clevertree:// (it hands other components' links to their binaries).
  if ! XDG_DATA_HOME="$data" XDG_CONFIG_HOME="$cfg" "$root/current/bin/clevertree-music" --register-scheme; then
    log "warn: --register-scheme failed; writing the .desktop entry directly"
    sed "s|^Exec=clevertree-music|Exec=\"$root/current/bin/clevertree-music\"|" \
      "$root/current/share/applications/chat.clevertree.ct-music.desktop" >"$apps/chat.clevertree.ct-music.desktop"
    XDG_DATA_HOME="$data" XDG_CONFIG_HOME="$cfg" \
      xdg-mime default chat.clevertree.ct-music.desktop x-scheme-handler/clevertree 2>/dev/null || true
  fi
  sed "s|^Exec=clevertree-chat|Exec=\"$root/current/bin/clevertree-chat\"|" \
    "$root/current/share/applications/chat.clevertree.ct-chat.desktop" >"$apps/chat.clevertree.ct-chat.desktop"
  update-desktop-database "$apps" 2>/dev/null || true

  if [[ "$AUTOSTART" == "1" ]]; then
    mkdir -p "$cfg/autostart"
    {
      sed "s|^Exec=.*|Exec=\"$root/current/bin/clevertree-music\"|; /^MimeType=/d" \
        "$root/current/share/applications/chat.clevertree.ct-music.desktop"
      echo "X-GNOME-Autostart-enabled=true"
    } >"$cfg/autostart/chat.clevertree.ct-music.desktop"
  else
    rm -f "$cfg/autostart/chat.clevertree.ct-music.desktop"
  fi

  log "installed $VERSION → $root/$VERSION"
  log "  run: clevertree-music · clevertree-chat · xdg-open clevertree://component/ct-music"
}

install_macos() {
  local dest="$HOME/Applications"
  local lsregister=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
  for b in "${APPS[@]}"; do
    fetch_asset "platforms.macos-universal.dmg.$b" "$TMP/$b.dmg"
  done
  [[ "$DRY" == "1" ]] && { log "dry run: verified $TMP/*.dmg"; return; }

  mkdir -p "$dest"
  for b in "${APPS[@]}"; do
    local mnt="$TMP/mnt-$b" app
    mkdir -p "$mnt"
    hdiutil attach -nobrowse -readonly -quiet -mountpoint "$mnt" "$TMP/$b.dmg"
    app="$(find "$mnt" -maxdepth 1 -name '*.app' | head -1)"
    [[ -n "$app" ]] || { hdiutil detach -quiet "$mnt"; die "no .app in $b.dmg"; }
    rm -rf "${dest:?}/$(basename "$app")"
    ditto "$app" "$dest/$(basename "$app")"
    hdiutil detach -quiet "$mnt"
    xattr -dr com.apple.quarantine "$dest/$(basename "$app")" 2>/dev/null || true
    [[ -x "$lsregister" ]] && "$lsregister" -f "$dest/$(basename "$app")"
  done

  local plist="$HOME/Library/LaunchAgents/chat.clevertree.ct-music.plist"
  if [[ "$AUTOSTART" == "1" ]]; then
    mkdir -p "$(dirname "$plist")"
    cat >"$plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>chat.clevertree.ct-music</string>
  <key>ProgramArguments</key><array>
    <string>/usr/bin/open</string><string>-a</string><string>$dest/Clevertree Music.app</string>
  </array>
  <key>RunAtLoad</key><true/>
</dict></plist>
EOF
    launchctl unload "$plist" 2>/dev/null || true
    launchctl load "$plist" 2>/dev/null || true
  else
    launchctl unload "$plist" 2>/dev/null || true
    rm -f "$plist"
  fi

  log "installed $VERSION → $dest/Clevertree Music.app, $dest/Clevertree Chat.app"
  log "  open: open clevertree://component/ct-music"
}

case "$OS" in
  Linux) install_linux ;;
  Darwin) install_macos ;;
  *) skip "unsupported OS $OS" ;;
esac
