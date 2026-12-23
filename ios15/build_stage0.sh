#!/bin/bash
# iOS 15 第 0 步工具：在 Mac 上从 Encore-Lite 仓库根目录运行
#   bash ios15/build_stage0.sh
# 产物在 build/ios15/：
#   EncoreInstaller.dylib  arm64e（A15 上 installd/appstored 是 arm64e，必须有这个切片）
#   ipadecrypt-helper      arm64 + entitlements
#   ios-imports            导入探针
#   symbol-check           无导出表库的逐符号检查
set -euo pipefail
cd "$(dirname "$0")/.."
SDK=$(xcrun --sdk iphoneos --show-sdk-path)
OUT=build/ios15
mkdir -p "$OUT"
CC=(xcrun --sdk iphoneos clang -isysroot "$SDK" -miphoneos-version-min=15.0)

# 1. 安装器补丁（打过 0001 补丁的 EncoreInstaller.m）
grep -q 'major != 15' tweak/installer/EncoreInstaller.m || { echo '先 git apply ios15/0001-installer-allow-ios15.patch'; exit 1; }
"${CC[@]}" -arch arm64e -arch arm64 -fobjc-arc -O2 -dynamiclib -framework Foundation \
  -install_name @rpath/EncoreInstaller.dylib tweak/installer/EncoreInstaller.m -o "$OUT/EncoreInstaller.dylib"
ldid -S "$OUT/EncoreInstaller.dylib"
cp tweak/installer/EncoreInstaller.plist "$OUT/"

# 2. 解密助手（Encore 注释里已在 15.1 / 15.4.1 / 15.8.1 验证过 dyld 补丁）
objs=()
for f in third_party/ipadecrypt-helper/*.c; do
  o="$OUT/$(basename "${f%.c}").o"
  "${CC[@]}" -arch arm64 -O2 -Wno-deprecated-declarations -Wno-unused-function -c "$f" -o "$o"
  objs+=("$o")
done
"${CC[@]}" -arch arm64 "${objs[@]}" -lz -o "$OUT/ipadecrypt-helper"
ldid -Sthird_party/ipadecrypt-helper/entitlements.plist "$OUT/ipadecrypt-helper"
rm -f "$OUT"/*.o

# 3. 探针
"${CC[@]}" -arch arm64 -O2 -Wall diagnostics/ios-imports.c -o "$OUT/ios-imports"
"${CC[@]}" -arch arm64 -O1 diagnostics/symbol-check.c -o "$OUT/symbol-check"
ldid -S "$OUT/ios-imports"; ldid -S "$OUT/symbol-check"

chmod 755 "$OUT"/ipadecrypt-helper "$OUT"/ios-imports "$OUT"/symbol-check
shasum -a 256 "$OUT"/*
