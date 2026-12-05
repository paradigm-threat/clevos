#!/usr/bin/env bash
# Publish Windows package to smb://nobiserv.local/public/Relay/clevos-windows/
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
"$ROOT/scripts/package-windows-w3.sh"
ZIP="$ROOT/dist/clevos-windows-w3.zip"
SHARE="${CLEVOS_SMB_SHARE:-//nobiserv.local/public}"
REMOTE_DIR="Relay/clevos-windows"

if [[ -d /mnt/nobiserv-public/Relay ]]; then
  DEST="/mnt/nobiserv-public/Relay/clevos-windows"
  mkdir -p "$DEST/latest"
  cp -f "$ZIP" "$DEST/"
  rm -rf "$DEST/latest"/*
  unzip -o "$ZIP" -d "$DEST/latest"
  cp -f "$ROOT/scripts/windows/install.ps1" "$DEST/" 2>/dev/null || true
  cat > "$DEST/../INDEX.md" <<EOF
# Relay share

- \`clevos-windows/\` — Windows W3 package (\`clevos-windows-w3.zip\`)
- Unpack or run \`Install-Clevos.ps1\` from \`latest/clevos-windows-w3/\`
- One-liner (forge): see https://github.com/paradigm-threat/clevos
EOF
  echo "Published to $DEST"
  exit 0
fi

# smbclient guest/user
export SMBUSER="${SMBUSER:-guest}"
smbclient "$SHARE" -N -c "mkdir Relay; mkdir $REMOTE_DIR; put $ZIP $REMOTE_DIR/clevos-windows-w3.zip" \
  || smbclient "$SHARE" -U "$SMBUSER" -c "mkdir Relay; mkdir $REMOTE_DIR; put $ZIP $REMOTE_DIR/clevos-windows-w3.zip"
echo "Uploaded via smbclient to $SHARE/$REMOTE_DIR/"
