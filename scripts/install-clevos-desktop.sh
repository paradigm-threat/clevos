#!/usr/bin/env bash
# curl -fsSL …/install-clevos-desktop.sh | bash
# Release entry point for Linux and macOS: runs the installer for this OS
# (install-clevos-desktop-linux.sh / -macos.sh from the same release).
set -euo pipefail
BASE="${CLEVOS_INSTALL_BASE:-https://github.com/paradigm-threat/clevos/releases/latest/download}"
case "$(uname -s)" in
  Linux) os=linux ;;
  Darwin) os=macos ;;
  *) echo "clevos: unsupported OS $(uname -s); on Windows use install.ps1" >&2; exit 1 ;;
esac

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" 2>/dev/null && pwd || pwd)"
if [[ -f "$SCRIPT_DIR/$os/install-clevos-desktop.sh" ]]; then
  exec bash "$SCRIPT_DIR/$os/install-clevos-desktop.sh"
fi

tmp="$(mktemp)"
trap 'rm -f "$tmp"' EXIT
curl -fsSL "$BASE/install-clevos-desktop-$os.sh" -o "$tmp"
CLEVOS_INSTALL_BASE="$BASE" bash "$tmp"
