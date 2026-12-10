#!/usr/bin/env bash
# Fetch the pinned clevertree-components Android artifacts and verify their sha256.
#
#   scripts/android/fetch-clevertree-components.sh [--out DIR] [--adb-install] [--maven]
#
#   (default)      APK → DIR/clevertree-components-<ver>.apk
#   --adb-install  then `adb install -r` it (the side-by-side component APK ClevOS opens
#                  through clevertree://component/<id>)
#   --maven        also fetch + unzip the Maven repo (AARs + POMs) into DIR/maven, for an
#                  APK flavor that bundles the components (docs/NATIVE_COMPONENTS.md)
#
# Pin: $CLEVERTREE_COMPONENTS_PIN or components.version.json at the repo root.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
PIN="${CLEVERTREE_COMPONENTS_PIN:-$ROOT/components.version.json}"
OUT="$ROOT/dist/android-components"
ADB=0 MAVEN=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --out) OUT="$2"; shift ;;
    --adb-install) ADB=1 ;;
    --maven) MAVEN=1 ;;
    *) echo "unknown option: $1" >&2; exit 2 ;;
  esac
  shift
done

get() { python3 -c 'import json,sys
v=json.load(open(sys.argv[1]))
for k in sys.argv[2].split("."): v=(v or {}).get(k)
print(v or "")' "$PIN" "$1"; }

fetch() { # <asset dot.path> <dest>
  local url sha got
  url="$(get "$1.url")" sha="$(get "$1.sha256")"
  [[ -n "$url" && -n "$sha" ]] || { echo "$1 not in $PIN (status: $(get status))" >&2; exit 1; }
  curl -fsSL --retry 3 --proto '=https,file' -o "$2" "$url"
  got="$(sha256sum "$2" | cut -d' ' -f1)"
  [[ "$got" == "$sha" ]] || { rm -f "$2"; echo "sha256 mismatch for $url" >&2; exit 1; }
  echo "verified $2"
}

mkdir -p "$OUT"
VERSION="$(get version)"
APK="$OUT/clevertree-components-$VERSION.apk"
fetch platforms.android.apk "$APK"
if [[ $MAVEN == 1 ]]; then
  fetch platforms.android.maven "$OUT/maven.zip"
  rm -rf "$OUT/maven" && mkdir -p "$OUT/maven"
  unzip -q "$OUT/maven.zip" -d "$OUT/maven"
  echo "maven repo → $OUT/maven (chat.clevertree.components:music:$VERSION, …)"
fi
if [[ $ADB == 1 ]]; then
  adb install -r "$APK"
fi
