#!/usr/bin/env bash
# Local smoke for forge assets + tray binary (no Windows UI).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
fail=0

echo "== forge assets =="
for path in install.ps1 clevos-windows-w3.zip install-clevos-desktop.sh install-clevos-desktop-linux.sh install-clevos-desktop-macos.sh version.json clevos-tray clevos-tray-linux-x86_64; do
  code=$(curl -sSL -o /dev/null -w "%{http_code}" \
    "https://github.com/paradigm-threat/clevos/releases/latest/download/$path" || true)
  echo "  $path -> HTTP $code"
  if [[ "$code" != "200" && "$code" != "302" ]]; then
    echo "  FAIL $path" >&2
    fail=1
  fi
done

echo "== tray --check-updates =="
BIN="$ROOT/target/release/clevos-tray"
if [[ ! -x "$BIN" ]]; then
  (cd "$ROOT" && cargo build -p clevos-tray --release)
fi
out=$("$BIN" --check-updates --version-json "$ROOT/version.json" 2>&1) || true
echo "  $out"
if [[ "$out" != up_to_date* && "$out" != update_available* ]]; then
  echo "  FAIL unexpected tray output" >&2
  fail=1
fi

echo "== zip contents =="
"$ROOT/scripts/package-windows-w3.sh" >/dev/null
unzip -l "$ROOT/dist/clevos-windows-w3.zip" | grep -E 'Install-Clevos|Start-Clevos|Uninstall|Check-Clevos|version.json' || fail=1

if [[ "$fail" -ne 0 ]]; then
  echo "SMOKE FAIL" >&2
  exit 1
fi
echo "SMOKE OK"
