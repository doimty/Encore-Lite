#!/bin/bash
# Host-side (macOS 27) checks of the hand-written parts of the prototype.
set -euo pipefail
D="$(cd "$(dirname "$0")" && pwd)"; OUT="$D/../../../../../build/modern/swiftrt/proto/tests"; mkdir -p "$OUT"
SDK=$(xcrun --show-sdk-path)
clang -O1 -isysroot "$SDK" -Wno-incompatible-library-redeclaration "$D/fixedarray_check.c" "$D/../runtime.c" -o "$OUT/fixedarray_check" \
  -L"$SDK/usr/lib/swift" -lswiftCore -lswift_Concurrency -Wl,-undefined,dynamic_lookup 2>&1 | grep -v warning || true
"$OUT/fixedarray_check"
