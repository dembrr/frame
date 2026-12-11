#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/.."
configuration="${1:-Debug}"
case "$configuration" in
  Debug|Release) ;;
  *) echo "Usage: bash scripts/dev-build.sh [Debug|Release]" >&2; exit 2 ;;
esac

identity="${FRAME_SIGN_IDENTITY:-}"
if [[ -z "$identity" ]]; then
  identities="$(security find-identity -v -p codesigning | awk '/"Apple Development:/{print $2}')"
  count="$(printf '%s\n' "$identities" | awk 'NF{n++} END{print n+0}')"
  if [[ "$count" != 1 ]]; then
    echo "Exactly one Apple Development identity required for automatic selection." >&2
    echo "Run security find-identity -v -p codesigning and set FRAME_SIGN_IDENTITY locally." >&2
    exit 1
  fi
  identity="$identities"
fi

xcodebuild -project Frame.xcodeproj -scheme Frame \
  -configuration "$configuration" \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath build \
  CODE_SIGN_STYLE=Manual "CODE_SIGN_IDENTITY=$identity" \
  -quiet build

app="build/Build/Products/$configuration/Frame.app"
codesign --verify --strict "$app"
signature="$(codesign -dv --verbose=4 "$app" 2>&1)"
if ! grep -q '^Authority=Apple Development:' <<< "$signature"; then
  echo "Expected Apple Development signature; refusing to launch." >&2
  exit 1
fi
echo "BUILD SUCCEEDED ($configuration, Apple Development)"
open "$app"
