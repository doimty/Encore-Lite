#!/bin/bash
# Only our own fixtures are staged. Default test uses sibling libraries.
set -euo pipefail
cd "$(dirname "$0")/.."
helper="${ENCORE_PHONE_HELPER:-local/takeover/phone}"
test -x "$helper"
work=$(mktemp -d build/observation/test.XXXXXXXX)
dest=$("$helper" 'mktemp -d /usr/local/bin/encore-observation.XXXXXXXX')
[[ "$dest" =~ ^/usr/local/bin/encore-observation\.[A-Za-z0-9]{8}$ ]]
cleanup_observation() {
    rm -f "$work/"{tracking,libswiftObservation.dylib,EncoreApps16.dylib}
    rmdir "$work"
    "$helper" "cd '$dest' && rm -f tracking libswiftObservation.dylib EncoreApps16.dylib && rmdir '$dest'"
}
trap cleanup_observation EXIT
cp build/observation/tracking "$work/"
case "${1:-isolated}" in
  isolated)
    cp build/mobile/EncoreApps16.dylib build/observation/libswiftObservation.dylib "$work/"
    install_name_tool -change /usr/lib/swift/libswiftObservation.dylib @loader_path/libswiftObservation.dylib "$work/tracking"
    install_name_tool -change /usr/lib/EncoreApps16.dylib @loader_path/EncoreApps16.dylib "$work/libswiftObservation.dylib"
    codesign -f -s - "$work/libswiftObservation.dylib"
    codesign -f -s - "$work/tracking"
    ;;
  installed) ;;
  *) exit 2 ;;
esac
for file in "$work/"*; do
    codesign --verify --strict "$file"
    name=$(basename "$file")
    hash=$(shasum -a 256 "$file" | cut -c1-64)
    "$helper" "set -e; cd '$dest'; cat > '$name'; echo '$hash  $name' | sha256sum -c -; chmod 755 '$name'" < "$file"
done
"$helper" "cd '$dest' && ./tracking"
