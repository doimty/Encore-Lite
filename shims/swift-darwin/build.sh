#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
sdk="${1:?provide the directory containing the iOS 16 text-based stubs}"
src=shims/swift-darwin
out=build/swift-darwin
mkdir -p "$out"
for name in errno stdio; do
    library="$out/libswift_$name.dylib"
    clang -target arm64-apple-ios16.0 -O2 -Wall -Werror -Wno-incompatible-sysroot -nostdinc \
        -DOVERLAY="\"$name\"" -c "$src/Overlay.c" -o "$out/$name.o"
    xcrun ld -dylib -arch arm64 -platform_version ios 16.0 16.0 \
        -install_name /usr/lib/swift/libswift_"$name".dylib -current_version 1.0 -compatibility_version 1.0 \
        -reexported_symbols_list "$src/$name.txt" "$out/$name.o" \
        "$sdk/libswiftDarwin.dylib.tbd" "$sdk/libSystem.B.dylib.tbd" -o "$library"
    codesign -f -s - "$library"
    codesign --verify --strict "$library"
    dyld_info -exports "$library" > "$out/$name.exports"
    diff -u "$src/$name.txt" <(awk '/\[re-export\]/ && /from libswiftDarwin/ {print $2}' "$out/$name.exports" | LC_ALL=C sort)
    grep -Fq "__swift_FORCE_LOAD_\$_swift_$name" "$out/$name.exports"
    shasum -a 256 "$library"
done
clang -target arm64-apple-ios16.0 -mcpu=apple-a11 -isysroot "$(xcrun --show-sdk-path)" -O2 \
    -Werror -Wall -Wno-incompatible-sysroot -c tests/swift-darwin/Probe.c -o "$out/test.o"
xcrun ld -arch arm64 -platform_version ios 16.0 16.0 "$out/test.o" "$sdk/libSystem.B.dylib.tbd" -o "$out/probe"
codesign -f -s - "$out/probe"
codesign --verify --strict "$out/probe"
