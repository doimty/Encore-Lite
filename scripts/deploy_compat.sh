#!/bin/bash
# Atomically install build/mobile/EncoreApps16.dylib as /usr/lib/EncoreApps16.dylib
# on the USB-connected phone. Running apps keep their mapped copy; the previous
# library is kept as /var/root/EncoreApps16.previous.dylib.
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd)
CHECK_ONLY=0
if [[ ${1:-} == --check-only ]]; then
    CHECK_ONLY=1
    shift
fi
if (( $# > 1 )); then
    echo "usage: $0 [--check-only] [EncoreApps16.dylib]" >&2
    exit 2
fi
LIB=${1:-$ROOT/build/mobile/EncoreApps16.dylib}
# The resolver test is itself loaded by dyld. Reject executables and
# unrelated libraries before contacting the phone or rotating its backup.
if ! otool -hv "$LIB" | awk '$1 == "MH_MAGIC_64" { n++; if ($2 == "ARM64" && $5 == "DYLIB") ok++ }
    END { exit !(n == 1 && ok == 1) }' ||
   [[ $(otool -D "$LIB" | tail -n +2) != /usr/lib/EncoreApps16.dylib ]]; then
    echo "Expected an arm64 dylib with install name /usr/lib/EncoreApps16.dylib" >&2
    exit 1
fi
codesign --verify --strict "$LIB"
HASH=$(shasum -a 256 "$LIB" | cut -d' ' -f1)
if (( CHECK_ONLY )); then
    printf 'Verified %s  %s\n' "$HASH" "$LIB"
    exit 0
fi
"$ROOT/local/takeover/phone" "set -eu
cp -p /usr/lib/EncoreApps16.dylib /var/root/EncoreApps16.previous.dylib 2>/dev/null || true
t=\$(mktemp /usr/lib/.EncoreApps16.XXXXXX)
cat > \"\$t\"
echo '$HASH  '\"\$t\" | sha256sum -c - >/dev/null
chmod 755 \"\$t\"; chown root:wheel \"\$t\"
mv -f \"\$t\" /usr/lib/EncoreApps16.dylib
sha256sum /usr/lib/EncoreApps16.dylib" < "$LIB"
