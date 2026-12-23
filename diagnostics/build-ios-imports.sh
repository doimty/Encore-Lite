#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/diagnostics
out=build/diagnostics/ios-imports
clang -target arm64-apple-ios16.0 -isysroot "$(xcrun --show-sdk-path)" -O2 -Wall -Werror -Wno-incompatible-sysroot -c diagnostics/ios-imports.c -o "$out.o"
xcrun ld -arch arm64 -platform_version ios 16.0 16.0 -o "$out" "$out.o" "${1:?iOS 16 text-based library directory}/libSystem.B.dylib.tbd"
codesign -f -s - "$out"
codesign --verify --strict "$out"
shasum -a 256 "$out"
