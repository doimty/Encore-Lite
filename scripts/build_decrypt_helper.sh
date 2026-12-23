#!/bin/bash
# Build the vendored ipadecrypt on-device decrypt helper (see third_party/ipadecrypt-helper).
set -euo pipefail
cd "$(dirname "$0")/.."
SRC=third_party/ipadecrypt-helper
SDK=$(xcrun --show-sdk-path)
TBDS=${ENCORE_IOS16_TBDS:-$(cd "$(dirname "$0")/.." && pwd)/build/sdk131/ios16_tbds}
OUT=build/decrypt
mkdir -p "$OUT"
tmp=$(mktemp -d "${TMPDIR:-/tmp}/encore-decrypt-build.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
objs=()
for f in "$SRC"/*.c; do
  o="$tmp/$(basename "${f%.c}").o"
  clang -target arm64-apple-ios16.0 -mcpu=apple-a11 -isysroot "$SDK" \
    -Wno-incompatible-sysroot -O2 -Wno-deprecated-declarations -Wno-unused-function \
    -c "$f" -o "$o"
  objs+=("$o")
done
xcrun ld -arch arm64 -platform_version ios 16.0 16.0 -o "$OUT/ipadecrypt-helper-arm64" \
  "${objs[@]}" "$TBDS/libSystem.B.dylib.tbd" "$TBDS/libz.1.dylib.tbd"
ldid -S"$SRC/entitlements.plist" "$OUT/ipadecrypt-helper-arm64"
chmod 755 "$OUT/ipadecrypt-helper-arm64"
shasum -a 256 "$OUT/ipadecrypt-helper-arm64"
