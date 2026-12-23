# Encore-Lite → iOS 15 移植 · 第 0 步

目标：在 iPhone 13 Pro Max（A15，iOS 15.1.1，Dopamine RootHide）上，量出一个要求 iOS 17/18 的应用到底缺多少符号，决定走哪条路线。

全部只读，不改应用。

## 改了什么

| 文件 | 作用 |
|---|---|
| `0001-installer-allow-ios15.patch` | EncoreInstaller 原来只在 iOS 16 生效，改成 15 和 16。它全部用 ObjC 运行时 hook，iOS 15 上不存在的方法会自动跳过 |
| `build_stage0.sh` | 用 Xcode SDK 直接编到 iOS 15，不再依赖未公开的 `ios16_tbds`。**安装器带 arm64e 切片**：A15 上 installd / appstored 是 arm64e，原版只编 arm64（A11）注入不进去 |
| `measure.py` | 推工具到 `/private/var/tmp/encore15`（RootHide 下 `/usr/local/bin` 不可写），对包里每个 Mach-O 跑 `ios-imports --all`，出分组报告 |

解密助手不用改：Encore 的 `dyld_patch.c` 注释写明已在 15.1、15.4.1、15.8.1 上验证过（arm64 和 arm64e）。

## 步骤

需要：Mac + Xcode 命令行工具、`ldid`、`libimobiledevice`（`ideviceinstaller`、`iproxy`）、Python 3；手机装好 OpenSSH，root 能用密钥登录。

```sh
# 0. 拿源码（这个分支已经打好 0001 补丁）
git clone -b ios15-stage0 https://github.com/doimty/Encore-Lite && cd Encore-Lite

# 1. 手机通道（照 Encore 示例）
mkdir -p local/takeover && cp scripts/phone.example.sh local/takeover/phone && chmod +x local/takeover/phone
local/takeover/phone 'sw_vers'          # 应该打印 15.1.1

# 2. 编工具
bash ios15/build_stage0.sh

# 3. 装安装器补丁：把 build/ios15/EncoreInstaller.dylib 和 .plist
#    放进越狱的插件目录（RootHide 下是 jbroot 里的 Library/MobileSubstrate/DynamicLibraries），然后：
local/takeover/phone 'killall -9 installd appstored installcoordinationd 2>/dev/null; true'

# 4. 手机 App Store 里装 Todoist（应该不再提示需要 iOS 17）

# 5. 量
python3 ios15/measure.py --bundle-id com.todoist.ios --decrypt
```

结果在 `local/ios15/com.todoist.ios/report.md`，把它发给我就行。

## 预期会遇到的

- 第 4 步装完 Todoist 会打不开，这是正常的：缺的符号还没补。
- App Store 仍然拦：看 `log stream --predicate 'eventMessage CONTAINS "EncoreInstaller"'` 里有没有 `loaded in appstored`。没有就是没注入上，多半是插件目录或签名问题。
- `--decrypt` 失败：iOS 15 的 FairPlay 可能不认这个版本的 `.supp`，先把 `decrypt.log` 发我。量符号不需要解密。
- 关掉补丁：`touch /private/var/tmp/encore-installer.off`。

## 报告出来之后

- 缺的主要在 UIKit / Foundation / Swift 运行时，SwiftUI 不多 → 路线 A（补丁库，保留 iOS 15 SwiftUI）
- SwiftUI 缺几百上千 → 路线 B（搬 iOS 27 SwiftUI），先评估 UIKit/TextKit/RenderBox 缺口
