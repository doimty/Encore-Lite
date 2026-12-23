#!/bin/bash
# Compile local diagnostics, verify the connected test phone's copy and
# remove the temporary command after each run. No network request is made.
set -euo pipefail
cd "$(dirname "$0")/.."
sdk="${1:-/private/tmp/ios16_tbds}"
helper="${ENCORE_PHONE_HELPER:-local/takeover/phone}"
test -x "$helper"
mkdir -p build/webkit
for test_name in AddressSpace JavaScript; do
    bin="build/webkit/$test_name"
    clang -target arm64-apple-ios16.0 -mcpu=apple-a11 -isysroot "$(xcrun --show-sdk-path)" \
        -Wall -Werror -Wno-incompatible-sysroot -O2 -c "tests/webkit/$test_name.c" -o "$bin.o"
    libs=("$sdk/libSystem.B.dylib.tbd")
    if [[ "$test_name" == JavaScript ]]; then libs+=("$sdk/JavaScriptCore.tbd"); fi
    xcrun ld -arch arm64 -platform_version ios 16.0 16.0 "$bin.o" "${libs[@]}" -o "$bin"
    codesign -f -s - "$bin"
    codesign --verify --strict "$bin"
    hash=$(shasum -a 256 "$bin" | cut -c1-64)
    "$helper" "set -e; file=\$(mktemp /usr/local/bin/encore-web.XXXXXXXX); trap 'rm -f \"\$file\"' EXIT; cat >\"\$file\"; echo \"$hash  \$file\" | sha256sum -c -; chmod 755 \"\$file\"; \"\$file\"" <"$bin"
done
