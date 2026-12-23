#!/bin/bash
# Regenerate everything under build/modern/swiftrt from the iOS 27 cache dumps (no phone access needed).
set -euo pipefail
cd "$(dirname "$0")/../../.."
CACHE=${ENCORE_IOS27_CACHE:-local/ios27/dyld_shared_cache_arm64e}
mkdir -p build/modern/swiftrt/ios27
for l in libswiftCore libswift_Concurrency libswiftObservation libswiftSynchronization libswift_StringProcessing libswiftRegexBuilder libswift_Builtin_float libswiftDistributed; do
  [ -f build/modern/swiftrt/ios27/$l.dylib ] || ipsw dyld extract $CACHE /usr/lib/swift/$l.dylib -o build/modern/swiftrt/ios27
done
bash scripts/modern/swiftrt/fetch_sources.sh                 # swift-6.4.2 sources (sparse, ~30 MB)
python3 -B scripts/modern/swiftrt/collect_missing.py         # 1. exact missing lists   -> missing.json
python3 -B scripts/modern/swiftrt/scan_apps.py               #    app binaries          -> app-imports.json  (slow: Duolingo)
python3 -B scripts/modern/swiftrt/app_summary.py             #                           -> app-missing.json
python3 -B scripts/modern/swiftrt/closure.py                 # 3A. call/reference closure in iOS 27 images
python3 -B scripts/modern/swiftrt/resolve_islands.py         #     names of out-of-image callees
python3 -B scripts/modern/swiftrt/hidden_types.py            #     types only reachable by mangled name
python3 -B scripts/modern/swiftrt/harvest.py                 # 3A prototype: arm64e -> arm64 code lift
python3 -B scripts/modern/swiftrt/proto/build_proto.py       # 3B/3C prototype dylib
python3 -B scripts/modern/swiftrt/verify_proto.py            #     nm proof
python3 -B scripts/modern/swiftrt/classify.py                # 2. classification tables -> classified.json
bash scripts/modern/swiftrt/proto/tests/run_host_tests.sh    #     FixedArray port vs macOS 27 runtime
