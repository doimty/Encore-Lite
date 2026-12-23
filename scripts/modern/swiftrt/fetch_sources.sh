#!/bin/bash
# Sparse checkout of the open-source Swift 6.4.2 sources that match the iOS 27.2 runtime
# (libswiftCore LC_SOURCE_VERSION 6.4.2.1.9 == tag swift-6.4.2-RELEASE) into build/modern/swiftrt/swift-6.4.2 (~30 MB).
set -euo pipefail
DEST="$(cd "$(dirname "$0")/../../.." && pwd)/build/modern/swiftrt/swift-6.4.2"
if [ ! -d "$DEST/.git" ]; then
  mkdir -p "$(dirname "$DEST")"
  git clone --depth 1 --branch swift-6.4.2-RELEASE --filter=blob:none --sparse https://github.com/swiftlang/swift "$DEST"
fi
cd "$DEST"
git sparse-checkout set --no-cone \
  stdlib/public/core stdlib/public/Concurrency stdlib/public/Observation stdlib/public/Synchronization \
  stdlib/public/runtime stdlib/public/SwiftShims stdlib/public/CompatibilityOverride stdlib/include \
  include/swift/ABI include/swift/Runtime include/swift/Basic include/swift/Demangling include/swift/Threading \
  '/lib/Demangling/' '/stdlib/public/LLVMSupport/' \
  include/swift/Reflection include/swift/AST/Ownership.h include/swift/AST/ReferenceStorage.def '/include/swift/AST/LayoutConstraintKind.h' '/include/swift/AST/RequirementKind.h' \
  '/include/swift/*.h' '/include/swift/*.def'
