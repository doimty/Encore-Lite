#!/bin/bash
# Verify the SDK list on the host, then optionally run the isolated device test.
set -euo pipefail
cd "$(dirname "$0")/.."
sdk="${ENCORE_IOS16_TBDS:-/private/tmp/ios16_tbds}"
python3 -B scripts/build_sdk_catalog.py --old "$sdk"
out=build/sdk
flags=(-std=c++20 -Wall -Werror -Ishims/sdk "-I$out")
clang++ "${flags[@]}" tests/sdk/Policy.cpp -o "$out/policy"
"$out/policy"
clang++ "${flags[@]}" -O2 -fblocks -fno-exceptions -fno-rtti -mcpu=apple-a11 \
    -target arm64-apple-ios16.0 -isysroot "$(xcrun --show-sdk-path)" -Wno-incompatible-sysroot \
    -c tests/sdk/Provider.cpp -o "$out/Provider.o"
xcrun ld -arch arm64 -platform_version ios 16.0 16.0 "$out/Provider.o" \
    "$sdk/libSystem.B.dylib.tbd" -o "$out/Provider"
codesign -f -s - "$out/Provider"
codesign --verify --strict "$out/Provider"
if [[ "${1:-}" == --phone ]]; then
    helper="${ENCORE_PHONE_HELPER:-local/takeover/phone}"
    digest=$(shasum -a256 "$out/Provider" | cut -c1-64)
    library=$(shasum -a256 build/mobile/EncoreApps16.dylib | cut -c1-64)
    "$helper" "set -eu
    echo '$library  /usr/lib/EncoreApps16.dylib' | sha256sum -c -
    t=\$(mktemp /usr/local/bin/encore-sdk.XXXXXXXX)
    trap 'rm -f \"\$t\"' EXIT
    cat > \"\$t\"
    echo \"$digest  \$t\" | sha256sum -c -
    chmod 755 \"\$t\"
    \"\$t\"" < "$out/Provider"
fi
