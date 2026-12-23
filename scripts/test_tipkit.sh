#!/bin/bash
# Test the shared tip rules and rendering with a sibling library. Nothing goes into an app.
set -euo pipefail
cd "$(dirname "$0")/.."
helper="${ENCORE_PHONE_HELPER:-local/takeover/phone}"
dest=$("$helper" 'mktemp -d /usr/local/bin/encore-tipkit.XXXXXXXX')
[[ "$dest" =~ ^/usr/local/bin/encore-tipkit\.[A-Za-z0-9]{8}$ ]]
cleanup_tipkit() {
    "$helper" "cd '$dest' && rm -f tip-client sdk-client TipKit && rmdir '$dest'"
}
trap cleanup_tipkit EXIT
for name in TipKit tip-client sdk-client; do
    file="build/tipkit/$name"
    codesign --verify --strict "$file"
    hash=$(shasum -a 256 "$file" | cut -c1-64)
    "$helper" "set -e; cd '$dest'; cat > '$name'; echo '$hash  $name' | sha256sum -c -; chmod 755 '$name'" < "$file"
done
"$helper" "cd '$dest' && ./tip-client && ./sdk-client"
