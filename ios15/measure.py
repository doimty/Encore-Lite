#!/usr/bin/env python3
"""第 0 步：量出一个 App Store 应用在 iOS 15 上缺多少符号。

在 Mac 上从 Encore-Lite 仓库根目录运行（先跑 ios15/build_stage0.sh，手机上装好 EncoreInstaller 并从 App Store 装好目标应用）：

  python3 ios15/measure.py --bundle-id com.todoist.ios
  python3 ios15/measure.py --bundle-id com.todoist.ios --decrypt     # 顺便在手机上解密并拉回 IPA，第 1 步要用

只读：探针只读 Mach-O 的加载命令和导入表（在 __LINKEDIT，没加密），不运行应用，不改任何文件。
结果在 local/ios15/<bundle-id>/：probe.txt（原始输出）、missing.json、report.md。
"""
import argparse
import json
import sys
import time
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / 'scripts'))
import rewrite_installed as ri  # noqa: E402  复用 phone / push_file / find_installed_path

REMOTE = '/private/var/tmp/encore15'   # RootHide 下 /usr/local/bin 不可写，统一放 /var/tmp

# 应用常见依赖按“谁来补”分组，方便估工作量
GROUPS = {
    'SwiftUI': ('SwiftUI', '_AppIntents_SwiftUI', '_StoreKit_SwiftUI', '_AVKit_SwiftUI', '_AuthenticationServices_SwiftUI',
                'SwiftUICore', 'Charts'),
    'UIKit': ('UIKit', 'libswiftUIKit', '_AppIntents_UIKit'),
    'Foundation': ('Foundation', 'CoreFoundation', 'libswiftFoundation', 'FoundationEssentials'),
    'Swift 运行时': ('libswiftCore', 'libswift_Concurrency', 'libswiftObservation', 'libswiftSynchronization',
                  'libswift_StringProcessing', 'libswiftRegexBuilder', 'libswiftDarwin', 'libswiftDispatch'),
    '图形/媒体': ('CoreGraphics', 'QuartzCore', 'CoreText', 'Metal', 'MetalKit', 'AVFoundation', 'AVKit', 'CoreImage',
              'CoreMedia', 'VideoToolbox', 'Photos', 'PhotosUI', 'ImageIO', 'Symbols'),
}


def group_of(lib):
    for g, names in GROUPS.items():
        if lib in names:
            return g
    return '其他框架'


def main():
    ap = argparse.ArgumentParser(description=__doc__.split('\n\n')[0])
    ap.add_argument('--bundle-id', required=True)
    ap.add_argument('--app', help='已安装 .app 在手机上的路径（ideviceinstaller 不可用时）')
    ap.add_argument('--phone', type=Path, default=ROOT / 'local/takeover/phone')
    ap.add_argument('--tools', type=Path, default=ROOT / 'build/ios15')
    ap.add_argument('--decrypt', action='store_true', help='同时解密并拉回 decrypted.ipa')
    args = ap.parse_args()
    ri.PHONE = args.phone.resolve()

    work = ROOT / 'local/ios15' / args.bundle_id
    work.mkdir(parents=True, exist_ok=True)

    ver = ri.phone_text('sw_vers -productVersion 2>/dev/null || uname -r').strip()
    print(f'手机系统: {ver}', flush=True)

    ri.phone(f'mkdir -p {REMOTE}')
    for name in ('ios-imports', 'ipadecrypt-helper'):
        p = args.tools / name
        if not p.is_file():
            raise SystemExit(f'缺 {p}，先跑 bash ios15/build_stage0.sh')
        ri.push_file(p, f'{REMOTE}/{name}')

    app = ri.find_installed_path(args)
    print(f'应用路径: {app}', flush=True)

    # 列出包里所有 Mach-O（手机上判断 magic，不拉整包）
    listing = ri.phone_text(
        f'cd {ri.sh_quote(app)} && find . -type f -size +4k | while IFS= read -r f; do '
        f'm=$(head -c4 "$f" | od -An -tx1 | tr -d " \\n"); '
        f'[ "$m" = "cffaedfe" ] && echo "${{f#./}}"; done')
    images = sorted(l for l in listing.splitlines() if l.strip())
    if not images:
        raise SystemExit('包里没找到 thin arm64 Mach-O')
    print(f'探测 {len(images)} 个 Mach-O ...', flush=True)

    script = ('set -u\n'
              f'cd {ri.sh_quote(app)}\n'
              'while IFS= read -r f; do\n'
              '  echo "=== $f"\n'
              f'  {REMOTE}/ios-imports "$f" --all 2>&1 || echo "PROBE_FAIL $?"\n'
              'done\n')
    text = ri.phone_text(script, input_bytes=('\n'.join(images) + '\n').encode())
    (work / 'probe.txt').write_text(text)

    missing = defaultdict(set)        # lib -> symbols
    unavailable = set()               # 整个库在 iOS 15 上不存在
    strong = defaultdict(int)         # lib -> 必需但缺的数量（来自 summary 行，按镜像累加）
    fails = []
    cur = None
    for line in text.splitlines():
        if line.startswith('=== '):
            cur = line[4:]
            continue
        if line.startswith('PROBE_FAIL'):
            fails.append(cur)
            continue
        parts = line.split('\t')
        if parts[0] in ('unresolved', 'unavailable') and len(parts) == 3:
            lib = ri.macho.lib_leaf(parts[1])
            missing[lib].add(parts[2])
            if parts[0] == 'unavailable':
                unavailable.add(lib)
        elif parts[0] == 'summary' and len(parts) >= 5:
            lib = ri.macho.lib_leaf(parts[1])
            try:
                strong[lib] += int(parts[4].split()[0])
            except ValueError:
                pass

    (work / 'missing.json').write_text(json.dumps(
        {k: sorted(v) for k, v in sorted(missing.items())}, ensure_ascii=False, indent=1))

    by_group = defaultdict(int)
    for lib, syms in missing.items():
        by_group[group_of(lib)] += len(syms)
    total = sum(len(v) for v in missing.values())
    swift = sum(1 for v in missing.values() for s in v if s.startswith(('_$s', '_swift_')))

    lines = [f'# {args.bundle_id} 在 iOS {ver} 上缺的符号', '',
             f'- Mach-O 数：{len(images)}（探针失败 {len(fails)}）',
             f'- 缺失符号（去重）：**{total}**，其中 Swift 符号 {swift}',
             f'- 整库不存在：{", ".join(sorted(unavailable)) or "无"}', '',
             '## 按补的人分组', '', '| 组 | 缺失 |', '|---|---|']
    lines += [f'| {g} | {n} |' for g, n in sorted(by_group.items(), key=lambda x: -x[1])]
    lines += ['', '## 按库', '', '| 库 | 缺失 | 其中镜像标为 unresolved 次数 |', '|---|---|---|']
    lines += [f'| {lib} | {len(s)} | {strong.get(lib, 0)} |'
              for lib, s in sorted(missing.items(), key=lambda x: -len(x[1]))]
    if fails:
        lines += ['', '## 探针失败', ''] + [f'- {f}' for f in fails]
    (work / 'report.md').write_text('\n'.join(lines) + '\n')
    print('\n'.join(lines[:12]))
    print(f'\n完整报告: {work / "report.md"}')

    if args.decrypt:
        ipa = work / 'decrypted.ipa'
        print('手机上解密 ...', flush=True)
        t0 = time.time()
        with open(ipa, 'wb') as out, open(work / 'decrypt.log', 'wb') as err:
            r = ri.subprocess.run([str(ri.PHONE), f'{REMOTE}/ipadecrypt-helper -q decrypt '
                                   f'{ri.sh_quote(args.bundle_id)} {ri.sh_quote(app)} -'], stdout=out, stderr=err)
        if r.returncode or ipa.stat().st_size < 1024:
            raise SystemExit(f'解密失败 ({r.returncode})，看 {work / "decrypt.log"}')
        print(f'解密完成 {ipa.stat().st_size / 1048576:.1f} MiB，{time.time() - t0:.0f}s')


if __name__ == '__main__':
    main()
