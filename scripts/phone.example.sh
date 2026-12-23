#!/bin/bash
# Example for local/takeover/phone: run a command on the USB-connected phone as root, passing stdin and stdout through.
#   local/takeover/phone 'uname -a'
set -eu
id=$(idevice_id -l | head -1)
test -n "$id"
pgrep -f "iproxy -u $id 2222" >/dev/null || { iproxy -u "$id" 2222:22 >/dev/null 2>&1 & disown; sleep 0.5; }
exec ssh -o BatchMode=yes -o HostKeyAlias="iphone-usb-$id" -o StrictHostKeyChecking=accept-new \
    -p 2222 -i "${ENCORE_PHONE_KEY:-$HOME/.ssh/id_ed25519}" root@127.0.0.1 "$@"
