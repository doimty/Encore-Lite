#!/bin/bash
# Test the failure contract with a sibling library. Nothing goes into an app.
set -euo pipefail
cd "$(dirname "$0")/.."
helper="${ENCORE_PHONE_HELPER:-local/takeover/phone}"
dest=$("$helper" 'mktemp -d /usr/local/bin/encore-contacts.XXXXXXXX')
[[ "$dest" =~ ^/usr/local/bin/encore-contacts\.[A-Za-z0-9]{8}$ ]]
cleanup_contacts() {
    "$helper" "cd '$dest' && rm -f contacts-client ContactProvider && rmdir '$dest'"
}
trap cleanup_contacts EXIT
for name in ContactProvider contacts-client; do
    file="build/contacts/$name"
    codesign --verify --strict "$file"
    hash=$(shasum -a 256 "$file" | cut -c1-64)
    "$helper" "set -e; cd '$dest'; cat > '$name'; echo '$hash  $name' | sha256sum -c -; chmod 755 '$name'" < "$file"
done
"$helper" "cd '$dest' && ./contacts-client"
