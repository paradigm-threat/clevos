#!/usr/bin/env bash
# Publish Windows package + optional exe + git bundle to NobiServ Public share.
# Prefer mount: /mnt/nobiserv-public/Relay/clevos-windows/
# Else smbclient: //nobiserv.local/public (override CLEVOS_SMB_SHARE)
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SHARE="${CLEVOS_SMB_SHARE:-//nobiserv.local/public}"
REMOTE_DIR="Relay/clevos-windows"
EXE=""
for cand in \
  "${CLEVOS_WIN_EXE:-}" \
  "$ROOT/clevos-tray.exe" \
  "$ROOT/dist/clevos-windows-w3/clevos-tray.exe" \
  "$ROOT/target/release/clevos-tray.exe" \
  "$ROOT/target/x86_64-pc-windows-gnu/release/clevos-tray.exe"
do
  if [[ -n "$cand" && -f "$cand" ]]; then
    EXE="$cand"
    break
  fi
done
# Package after resolving exe so the zip includes clevos-tray.exe when present
if [[ -n "$EXE" ]]; then
  export CLEVOS_WIN_EXE="$EXE"
fi
"$ROOT/scripts/package-windows-w3.sh"
ZIP="$ROOT/dist/clevos-windows-w3.zip"

# Git bundle of this repo for NAS mirror (repo + installer side-by-side)
BUNDLE="$(mktemp --suffix=-clevos.bundle)"
( cd "$ROOT" && git bundle create "$BUNDLE" --all )

write_index() {
  local dest="$1"
  cat > "$dest" <<EOF
# Relay / clevos-windows

- \`clevos-windows-w3.zip\` — Windows W3 installer package
- \`install.ps1\` — forge-style one-liner entry
- \`latest/\` — unpacked scripts (+ \`clevos-tray.exe\` when present)
- \`clevos.bundle\` — full git mirror (\`git clone clevos.bundle clevos\`)
- Forge: https://github.com/paradigm-threat/clevos/releases
EOF
}

publish_mount() {
  local DEST="/mnt/nobiserv-public/Relay/clevos-windows"
  mkdir -p "$DEST/latest"
  cp -f "$ZIP" "$DEST/"
  cp -f "$BUNDLE" "$DEST/clevos.bundle"
  cp -f "$ROOT/scripts/windows/install.ps1" "$DEST/" 2>/dev/null || true
  rm -rf "$DEST/latest"/*
  # Flat latest/ (docs UNC points at Install-Clevos.ps1 here)
  unzip -qo "$ZIP" -d "$DEST/_unpack"
  if [[ -d "$DEST/_unpack/clevos-windows-w3" ]]; then
    cp -f "$DEST/_unpack/clevos-windows-w3/"* "$DEST/latest/"
  else
    cp -f "$DEST/_unpack/"* "$DEST/latest/" 2>/dev/null || true
  fi
  rm -rf "$DEST/_unpack"
  if [[ -n "$EXE" ]]; then
    cp -f "$EXE" "$DEST/latest/clevos-tray.exe"
    cp -f "$EXE" "$DEST/clevos-tray.exe"
  fi
  write_index "$DEST/../INDEX.md"
  echo "Published to $DEST (exe=${EXE:-none})"
}

publish_smb() {
  export SMBUSER="${SMBUSER:-guest}"
  INSTALL_PS1="$ROOT/scripts/windows/install.ps1"
  INDEX_TMP="$(mktemp)"
  write_index "$INDEX_TMP"
  STAGE="$(mktemp -d)"
  unzip -qo "$ZIP" -d "$STAGE"
  local flat="$STAGE/clevos-windows-w3"
  [[ -d "$flat" ]] || flat="$STAGE"
  if [[ -n "$EXE" ]]; then
    cp -f "$EXE" "$flat/clevos-tray.exe"
  fi
  cmds="mkdir Relay; mkdir $REMOTE_DIR; mkdir $REMOTE_DIR/latest; put $ZIP $REMOTE_DIR/clevos-windows-w3.zip; put $INSTALL_PS1 $REMOTE_DIR/install.ps1; put $BUNDLE $REMOTE_DIR/clevos.bundle; put $INDEX_TMP Relay/INDEX.md; cd $REMOTE_DIR/latest; lcd $flat; put Install-Clevos.ps1; put Start-Clevos.cmd; put Check-ClevosUpdate.ps1; put Uninstall-Clevos.ps1; put Restore-ClevosExplorer.cmd; put install.ps1; put version.json; put README.txt; put tray-icon.png"
  if [[ -f "$flat/clevos-tray.exe" ]]; then
    cmds="$cmds; put clevos-tray.exe; cd ..; put clevos-tray.exe"
  fi
  smbclient "$SHARE" -N -c "$cmds" \
    || smbclient "$SHARE" -U "$SMBUSER" -c "$cmds"
  rm -rf "$STAGE" "$INDEX_TMP"
  echo "Uploaded via smbclient to $SHARE/$REMOTE_DIR/ (exe=${EXE:-none})"
}

if [[ -d /mnt/nobiserv-public/Relay ]]; then
  publish_mount
else
  publish_smb
fi
rm -f "$BUNDLE"
