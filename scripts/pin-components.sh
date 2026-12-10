#!/usr/bin/env bash
# Pin a clevertree-components release: copy its components.version.json to the repo root.
#
#   scripts/pin-components.sh v0.1.0             # from the GitHub release
#   scripts/pin-components.sh --file path.json    # from a local manifest (testing)
#
# Env: CLEVERTREE_COMPONENTS_REPO (default paradigm-threat/clevertree-components)
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
REPO="${CLEVERTREE_COMPONENTS_REPO:-paradigm-threat/clevertree-components}"
OUT="$ROOT/components.version.json"
TMP="$(mktemp)"
trap 'rm -f "$TMP"' EXIT

case "${1:-}" in
  --file) cp "${2:?path}" "$TMP" ;;
  v*) curl -fsSL --proto '=https' -o "$TMP" "https://github.com/$REPO/releases/download/$1/components.version.json" ;;
  *) echo "usage: $0 vX.Y.Z | --file manifest.json" >&2; exit 2 ;;
esac

python3 - "$TMP" <<'PY'
import json, re, sys
d = json.load(open(sys.argv[1]))
assert d.get("schema") == "clevertree-components.version.v1", "not a clevertree-components manifest"
need = {"linux-x86_64": "bundle", "windows-x86_64": "bundle", "macos-universal": "dmg", "android": "apk"}
for platform, kind in need.items():
    assert kind in d["platforms"].get(platform, {}), f"{platform}.{kind} missing"
for f in d["files"]:
    assert re.fullmatch(r"[0-9a-f]{64}", f["sha256"]), f"bad sha256 for {f['name']}"
print(f"ok: {d['tag']} with {len(d['files'])} files")
PY
cp "$TMP" "$OUT"
echo "pinned → $OUT"
