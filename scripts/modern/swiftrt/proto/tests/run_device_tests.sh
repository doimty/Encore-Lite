#!/bin/bash
# Device check of lookup.cpp against the compat library just built, without touching /usr/lib: the library is
# copied to /private/var/tmp/packtest and DYLD_LIBRARY_PATH makes the ported SwiftUI bind to that copy too.
# Runs pack_lookup.swift, then resolves every pack-shaped associated type witness and field type of the ported
# SwiftUI family (typeprobe sweep). Set PHONE to a command that runs its argument as root on the phone, and
# COMPAT to test a library other than build/modern/compat/EncoreModern16.dylib.
set -euo pipefail
D="$(cd "$(dirname "$0")" && pwd)"; ROOT="$(cd "$D/../../../../.." && pwd)"
OUT="$ROOT/build/modern/packtest"; mkdir -p "$OUT"
PHONE="${PHONE:-$ROOT/local/takeover/phone}"
REMOTE=/private/var/tmp/packtest
PROBE=/usr/local/bin/typeprobe-packs   # the exec policy kills binaries run from /private/var/tmp
SDK=$(xcrun --show-sdk-path)
device() { python3 -B -c "import sys; sys.path.insert(0, '$ROOT/scripts'); from apple_platform import target_platform; \
from pathlib import Path; target_platform(Path(sys.argv[1]), device=True)" "$1"; ldid -S "$1"; }

clang -target arm64-apple-ios16.0-macabi -isysroot "$SDK" -mcpu=apple-a11 "$ROOT/diagnostics/typeprobe.c" -o "$OUT/typeprobe"
# Built for a newer OS so the compiler accepts packs; flat lookup finds the back-deployed entry points in the compat.
xcrun swiftc -target arm64-apple-ios26.0-macabi -sdk "$SDK" -target-cpu apple-a11 -Onone -emit-library \
  -module-name PackLookup -Xfrontend -disable-autolink-frameworks -Xlinker -flat_namespace -Xlinker -no_data_const \
  -L "$SDK/usr/lib/swift" "$D/pack_lookup.swift" -o "$OUT/libPackLookup.dylib"
# iOS 16 cannot read a conformance descriptor with pack shape descriptors. Fold them out of the test's conditional
# conformance, as relink27.adapt_witness_packs does for the ported images.
python3 -I - "$OUT/libPackLookup.dylib" <<'FOLD'
import struct, sys
path = sys.argv[1]
data = bytearray(open(path, 'rb').read())
offset, folded = 32, 0
for _ in range(struct.unpack_from('<I', data, 16)[0]):
    command, size = struct.unpack_from('<II', data, offset)
    if command == 0x19:
        for j in range(struct.unpack_from('<I', data, offset + 64)[0]):
            section = offset + 72 + 80 * j
            if data[section:section + 16].rstrip(b'\0') != b'__swift5_proto':
                continue
            start, length = struct.unpack_from('<I', data, section + 48)[0], struct.unpack_from('<Q', data, section + 40)[0]
            for record in range(start, start + length, 4):
                descriptor = record + struct.unpack_from('<i', data, record)[0]
                flags = struct.unpack_from('<I', data, descriptor + 12)[0]
                if flags & ~0x38 != 0x1020100:     # one conditional requirement, one pack, generic witness table
                    continue
                sizes, instantiator, private = struct.unpack_from('<Iii', data, descriptor + 36)
                struct.pack_into('<Iii', data, descriptor + 28, sizes, instantiator + 8 if instantiator else 0,
                                 private + 8 if private else 0)
                struct.pack_into('<I', data, descriptor + 12, flags & 0xffffff)
                folded += 1
    offset += size
assert folded == 1, folded
open(path, 'wb').write(data)
FOLD
device "$OUT/typeprobe"; device "$OUT/libPackLookup.dylib"

{
  echo "load $REMOTE/EncoreModern16.dylib"
  echo "load /System/Library/Frameworks/Foundation.framework/Foundation"
  echo "load $REMOTE/libPackLookup.dylib"
  echo "call pack_lookup_test"
} > "$OUT/unit.spec"
# One process per image, so a crash in one image's metadata initializers does not hide the others.
IMAGES="SwiftUICore SwiftUI.framework Gestures DesignLibrary CoreTransferable TipKit AttributeGraph"
for image in $IMAGES; do
  {
    echo "load $REMOTE/EncoreModern16.dylib"
    echo "load /System/Library/Frameworks/UIKit.framework/UIKit"
    echo "load /usr/lib/encore27/SwiftUI.framework/SwiftUI"
    echo "load /usr/lib/encore27/${image%.framework}.framework/${image%.framework}"
    echo "sweep /usr/lib/encore27/$image"
  } > "$OUT/sweep-${image%.framework}.spec"
done
SWEEPS=$(cd "$OUT" && ls sweep-*.spec | sed 's/\.spec$//')

"$PHONE" "mkdir -p $REMOTE"
"$PHONE" "cat > $PROBE && chmod 755 $PROBE" < "$OUT/typeprobe"
for f in libPackLookup.dylib unit.spec $(cd "$OUT" && ls sweep-*.spec); do "$PHONE" "cat > $REMOTE/$f" < "$OUT/$f"; done
"$PHONE" "cat > $REMOTE/EncoreModern16.dylib" < "${COMPAT:-$ROOT/build/modern/compat/EncoreModern16.dylib}"
for spec in unit $SWEEPS; do
  echo "== $spec"
  "$PHONE" "cd $REMOTE && DYLD_LIBRARY_PATH=$REMOTE $PROBE $spec.spec 2>&1; echo exit \$?"
done
