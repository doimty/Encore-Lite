#!/usr/bin/env python3
"""Decrypt, rewrite, re-sign and inject the shared compatibility dylib into an installed iOS app.

usage: rewrite_installed.py --bundle-id com.example.app [--deploy] [options]
       rewrite_installed.py --app /path/on/phone/App.app [--deploy] [options]

The app must currently be the original App Store (FairPlay-encrypted) install
on the jailbroken phone. Workflow:

  1. Resolve the installed bundle path and read its Info.plist.
  2. Push/run the vendored on-device FairPlay decrypt helper and pull the
     decrypted IPA back to the Mac (work dir under local/rewrite/<id>/).
  3. Probe every Mach-O in the installed bundle with diagnostics/ios-imports
     on iOS 16 to find unresolved imports and symbols present only in Swift
     overlays.
  4. Rewrite each Mach-O with scripts/rewrite_app.py: add LC_LOAD_DYLIB for the
     shared compat library, redirect missing imports, weak-link what has no
     implementation, and re-sign nested bundles.
  5. With --deploy, back up the changed original files to backup-original.tar
     and atomically replace them in the installed container (owner _installd).

Nothing here names a specific app. Re-run after an App Store update (offload /
reinstall the Store build first so the installed binaries are untouched).
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import plistlib
import shlex
import shutil
import subprocess
import sys
import tarfile
import time

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
sys.path.insert(0, str(HERE))
import macho  # noqa: E402

PHONE = ROOT / 'local/takeover/phone'
COMPAT_LIB = ROOT / 'build/mobile/EncoreApps16.dylib'
CATALOG = ROOT / 'build/sdk/SDK16.tsv'
PROBE = ROOT / 'build/diagnostics/ios-imports'
HELPER = ROOT / 'build/decrypt/ipadecrypt-helper-arm64'
TBDS = Path(os.environ.get('ENCORE_IOS16_TBDS', str(Path(__file__).resolve().parent.parent / 'build/sdk131/ios16_tbds')))


def sh_quote(s):
    return shlex.quote(str(s))


def sha256_file(path):
    h = hashlib.sha256()
    with open(path, 'rb') as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b''):
            h.update(chunk)
    return h.hexdigest()


def phone(cmd, *, input_bytes=None, check=True, timeout=None):
    args = [str(PHONE), cmd]
    r = subprocess.run(args, input=input_bytes, capture_output=True, timeout=timeout)
    if check and r.returncode != 0:
        raise RuntimeError(f'phone command failed ({r.returncode}): {cmd}\n'
                           f'stdout: {r.stdout.decode(errors="replace")[:2000]}\n'
                           f'stderr: {r.stderr.decode(errors="replace")[:2000]}')
    return r


def phone_text(cmd, *, input_bytes=None, check=True):
    r = phone(cmd, input_bytes=input_bytes, check=check)
    return r.stdout.decode(errors='replace')


def push_file(local, remote, mode='755', verify=True):
    data = Path(local).read_bytes()
    digest = hashlib.sha256(data).hexdigest()
    if verify:
        r = phone(f'if [ -f {sh_quote(remote)} ]; then sha256sum {sh_quote(remote)} | cut -c1-64; else echo missing; fi',
                  check=False)
        current = r.stdout.decode(errors='replace').strip()
        if current == digest:
            return digest
    tmp = str(remote) + '.encore-new'
    phone(f'set -eu; cat > {sh_quote(tmp)}; chmod {mode} {sh_quote(tmp)}; '
          f'mv -f {sh_quote(tmp)} {sh_quote(remote)}', input_bytes=data)
    got = phone(f'sha256sum {sh_quote(remote)} | cut -c1-64').stdout.decode().strip()
    if got != digest:
        raise RuntimeError(f'upload hash mismatch for {remote}: {got} != {digest}')
    return digest


def find_installed_path(args):
    if args.app:
        return args.app.rstrip('/')
    cmd = ['ideviceinstaller', 'list', '--user', '--xml', '-a', 'CFBundleIdentifier', '-a', 'Path']
    try:
        out = subprocess.check_output(cmd, text=True, stderr=subprocess.DEVNULL)
        records = plistlib.loads(out.encode())
    except Exception as e:
        raise SystemExit(f'Could not list installed apps with ideviceinstaller: {e}; pass --app')
    for rec in records:
        if rec.get('CFBundleIdentifier') == args.bundle_id:
            return rec['Path']
    raise SystemExit(f'No user app with bundle id {args.bundle_id!r}')


def ensure_tool(local_path, build_cmd, label):
    local_path = Path(local_path)
    if local_path.is_file():
        return local_path
    print(f'[{label}] missing, building {local_path} ...', flush=True)
    subprocess.run(build_cmd, cwd=ROOT, check=True)
    if not local_path.is_file():
        raise SystemExit(f'build did not produce {local_path}')
    return local_path


def main():
    global PHONE
    ap = argparse.ArgumentParser(description=__doc__.split('\n\n')[0])
    group = ap.add_mutually_exclusive_group(required=True)
    group.add_argument('--bundle-id', help='installed app CFBundleIdentifier')
    group.add_argument('--app', help='installed .app path on the phone')
    ap.add_argument('--work', help='working directory on the Mac (default local/rewrite/<bundle-id>)')
    ap.add_argument('--compat', default='/usr/lib/EncoreApps16.dylib',
                    help='install path to LC_LOAD_DYLIB in rewritten binaries')
    ap.add_argument('--compat-lib', type=Path, default=COMPAT_LIB,
                    help='local compat dylib whose exports determine redirects')
    ap.add_argument('--catalog', type=Path, default=CATALOG)
    ap.add_argument('--forced', type=Path, default=ROOT / 'shims/mobile/forced.txt')
    ap.add_argument('--probe', type=Path, default=PROBE)
    ap.add_argument('--helper', type=Path, default=HELPER)
    ap.add_argument('--phone', type=Path, default=PHONE)
    ap.add_argument('--extra-dylib', action='append', default=[],
                    help='extra install path loaded by the main executable (diagnostics)')
    ap.add_argument('--force', action='store_true', help='process even if MinimumOSVersion <= 16')
    ap.add_argument('--reuse-decrypted', action='store_true',
                    help='reuse the decrypted bundle from a previous run instead of decrypting again '
                         '(use after changing only the compat library or rewriter)')
    ap.add_argument('--modern', action='store_true',
                    help='run the app on the iOS 27 SwiftUI family (EncoreModern; build/modern/manifest.json)')
    ap.add_argument('--deploy', action='store_true', help='replace changed files in the installed app')
    ap.add_argument('--kill', action='store_true', help='terminate the app before deploying')
    args = ap.parse_args()

    PHONE = Path(args.phone).resolve()
    modern = None
    if args.modern:
        modern = json.loads((ROOT / 'build/modern/manifest.json').read_text())
        args.compat = '/usr/lib/EncoreModern16.dylib'
        args.compat_lib = ROOT / 'build/modern/compat/EncoreModern16.dylib'
    if not PHONE.is_file():
        raise SystemExit(f'missing phone helper: {PHONE}')

    app = find_installed_path(args)
    info_bytes = phone(f'cat {sh_quote(app)}/Info.plist').stdout
    info = plistlib.loads(info_bytes)
    bundle_id = info.get('CFBundleIdentifier')
    execname = info.get('CFBundleExecutable')
    minos = str(info.get('MinimumOSVersion', '')).strip()
    if not bundle_id or not execname:
        raise SystemExit(f'Info.plist in {app} is missing CFBundleIdentifier/CFBundleExecutable')
    if args.bundle_id and bundle_id != args.bundle_id:
        raise SystemExit(f'bundle id mismatch: device {bundle_id} != {args.bundle_id}')
    major = int(minos.split('.', 1)[0]) if minos[:1].isdigit() else 0
    if major and major <= 16 and not args.force:
        print(f'{bundle_id}: MinimumOSVersion {minos} already supports iOS 16; skipping (use --force to override)')
        return 0
    print(f'Target: {bundle_id} {info.get("CFBundleShortVersionString", "?")} '
          f'(minimum iOS {minos or "?"}) at {app}', flush=True)

    work = Path(args.work) if args.work else ROOT / 'local/rewrite' / bundle_id
    work = work.resolve()
    work.mkdir(parents=True, exist_ok=True)

    # Build/push local tools.
    helper = ensure_tool(args.helper, ['bash', str(HERE / 'build_decrypt_helper.sh')], 'decrypt helper')
    probe = ensure_tool(args.probe, ['bash', str(ROOT / 'diagnostics/build-ios-imports.sh'), str(TBDS)], 'import probe')
    if not args.compat_lib.is_file():
        raise SystemExit(f'missing compat dylib: {args.compat_lib}')
    if not args.catalog.is_file():
        raise SystemExit(f'missing catalog: {args.catalog}; run scripts/build_sdk_catalog.py')
    remote_helper = '/private/var/tmp/encore-decrypt-helper'
    remote_probe = '/usr/local/bin/encore-ios-imports'
    push_file(helper, remote_helper)
    push_file(probe, remote_probe)
    checker = ROOT / 'build/diagnostics/symbol-check'
    if not checker.is_file():
        subprocess.run(['bash', '-c', f'clang -target arm64-apple-ios16.0 -isysroot $(xcrun --show-sdk-path) -O1 -o {checker} {ROOT}/diagnostics/symbol-check.c && codesign -f -s - {checker}'], check=True)
    push_file(checker, '/usr/local/bin/encore-symbol-check')
    print('Tools synced to phone', flush=True)

    # 1. Decrypt on device and pull IPA.
    ipa_path = work / 'decrypted.ipa'
    decrypt_log = work / 'decrypt.log'
    decrypted_root = work / 'decrypted'
    if args.reuse_decrypted and (decrypted_root / 'Payload').is_dir():
        print(f'Reusing decrypted bundle in {decrypted_root}', flush=True)
    else:
        print('Decrypting on-device ...', flush=True)
        t0 = time.time()
        with open(ipa_path, 'wb') as out, open(decrypt_log, 'wb') as err:
            r = subprocess.run([str(PHONE), f'{sh_quote(remote_helper)} -q decrypt '
                                f'{sh_quote(bundle_id)} {sh_quote(app)} -'],
                               stdout=out, stderr=err)
        if r.returncode != 0 or ipa_path.stat().st_size < 1024:
            raise SystemExit(f'decrypt helper failed ({r.returncode}); see {decrypt_log}')
        print(f'Decrypted IPA: {ipa_path} ({ipa_path.stat().st_size / 1048576:.1f} MiB, {time.time()-t0:.1f}s)', flush=True)
        if decrypted_root.exists():
            shutil.rmtree(decrypted_root)
        decrypted_root.mkdir()
        subprocess.run(['unzip', '-q', str(ipa_path), '-d', str(decrypted_root)], check=True)
    payload = decrypted_root / 'Payload'
    apps = sorted(p for p in payload.iterdir() if p.is_dir() and p.name.endswith('.app')) if payload.is_dir() else []
    if len(apps) != 1:
        raise SystemExit(f'expected one .app in IPA Payload, found {apps}')
    decrypted_app = apps[0]
    # Sanity check the decrypted Info.plist matches the installed app.
    dec_info = plistlib.loads((decrypted_app / 'Info.plist').read_bytes())
    if dec_info.get('CFBundleIdentifier') != bundle_id:
        raise SystemExit('decrypted IPA bundle id does not match installed app')

    macho_rels = []
    for dp, _dns, fns in os.walk(decrypted_app):
        for fn in sorted(fns):
            p = Path(dp) / fn
            if not p.is_symlink() and macho.is_thin_arm64_macho(str(p)):
                macho_rels.append(str(p.relative_to(decrypted_app)))
    macho_rels.sort()
    if not macho_rels:
        raise SystemExit('no thin arm64 Mach-O found in decoded bundle')
    print(f'Probing {len(macho_rels)} Mach-O images on iOS 16 ...', flush=True)

    # 2. Probe original installed binaries on the phone (metadata only) before touching them.
    probe_script = (
        'set -u\n'
        f'cd {sh_quote(app)}\n'
        'while IFS= read -r f; do\n'
        '  echo "=== $f"\n'
        f'  {sh_quote(remote_probe)} "$f" --all 2>&1 || echo "PROBE_FAIL $?"\n'
        'done\n'
    )
    probe_text = phone_text(probe_script, input_bytes=('\n'.join(macho_rels) + '\n').encode())
    (work / 'probe.txt').write_text(probe_text)
    missing = {}
    overlay = {}
    unavailable = set()
    cur = None
    for line in probe_text.splitlines():
        if line.startswith('=== '):
            cur = line[4:]
            continue
        parts = line.split('\t')
        if len(parts) != 3:
            continue
        kind, lib, sym = parts
        # Dynamic providers not in the probe's fixed table are named by their
        # path basename (e.g. libswiftPassKit.dylib); normalize to the same
        # leaf name rewrite_app derives from the Mach-O load command.
        lib = macho.lib_leaf(lib)
        if kind in ('unresolved', 'unavailable'):
            missing.setdefault(lib, set()).add(sym)
        if kind == 'unavailable':
            unavailable.add(lib)
        elif kind == 'overlay':
            overlay.setdefault(lib, set()).add(sym)
    # The probe above runs on the installed app, which an earlier run may already have
    # rewritten; it then reports nothing for imports that run left weak or redirected. So ask
    # the phone directly about every system import of the pristine binaries that no export
    # list covers. (Libraries with a list are judged offline by rewrite_app.py.)
    sys.path.insert(0, str(HERE))
    import rewrite_app as _ra
    queries = set()
    for rel in macho_rels:
        try:
            info = macho.parse_imports((decrypted_app / rel).read_bytes())
        except Exception:
            continue
        for ent in info['entries']:
            lib = ent['libpath']
            if (lib and lib.startswith(('/System/Library/', '/usr/lib/')) and ent['libord'] >= 1
                    and not _ra.ios16_exports(lib) and 'EncoreApps16' not in lib and not lib.startswith('/usr/lib/encore')
                    and ent['name'].startswith('_')):
                queries.add((lib, ent['name']))
    if queries:
        payload = ''.join(f'{lib}\t{name}\n' for lib, name in sorted(queries)).encode()
        out = phone_text('/usr/local/bin/encore-symbol-check', input_bytes=payload, check=False)
        found = 0
        for line in out.splitlines():
            parts = line.split('\t')
            if len(parts) == 2:
                leaf = macho.lib_leaf(parts[0])
                missing.setdefault(leaf, set()).add(parts[1])
                found += 1
        print(f'Checked {len(queries)} imports of libraries without export lists: {found} absent', flush=True)
    catalog_path = args.catalog
    if modern:
        # Some ports are only for apps that use the framework needing them (CoreData 27 for SwiftData apps).
        for extra in modern.get('conditional', []):
            triggers = {macho.lib_leaf(w) for w in extra['when']}
            for rel in macho_rels:
                try:
                    info = macho.parse_imports((decrypted_app / rel).read_bytes())
                except Exception:
                    continue
                if any(macho.lib_leaf(lib) in triggers for lib in info['ord_libs']):
                    modern['map'].update(extra['map'])
                    break
        # Imports of ported frameworks are judged against the iOS 27 copies, not iOS 16.
        moved = {macho.lib_leaf(old): new for old, new in modern['map'].items()}
        exports = {new: set(v) for new, v in modern['exports'].items()}
        swiftui_new = modern['map'].get('/System/Library/Frameworks/SwiftUI.framework/SwiftUI')
        core_new = modern['map'].get('/System/Library/Frameworks/SwiftUICore.framework/SwiftUICore')
        if swiftui_new and core_new:
            exports[swiftui_new] = exports.get(swiftui_new, set()) | exports.get(core_new, set())
        for leaf in moved:
            missing.pop(leaf, None)
            unavailable.discard(leaf)
        for rel in macho_rels:
            try:
                info = macho.parse_imports((decrypted_app / rel).read_bytes())
            except Exception:
                continue
            for ent in info['entries']:
                leaf = macho.lib_leaf(ent['libpath']) if ent['libpath'] else None
                if leaf in moved and ent['name'] not in exports.get(moved[leaf], set()):
                    missing.setdefault(leaf, set()).add(ent['name'])
        catalog_path = work / 'catalog-modern.tsv'
        with open(args.catalog) as src, open(catalog_path, 'w') as dst:
            for line in src:
                if macho.lib_leaf(line.split('\t', 1)[0]) not in moved:
                    dst.write(line)
    missing_path = work / 'missing.json'
    overlay_path = work / 'overlay.json'
    missing_path.write_text(json.dumps({k: sorted(v) for k, v in sorted(missing.items())}, indent=1))
    overlay_path.write_text(json.dumps({k: sorted(v) for k, v in sorted(overlay.items())}, indent=1))
    unavailable_path = work / 'unavailable.json'
    unavailable_path.write_text(json.dumps(sorted(unavailable), indent=1))
    print(f'Probe: {sum(len(v) for v in missing.values())} unresolved, '
          f'{sum(len(v) for v in overlay.values())} Swift-overlay symbols', flush=True)

    # 3. Rewrite and sign.
    rewritten_root = work / 'rewritten'
    if rewritten_root.exists():
        shutil.rmtree(rewritten_root)
    report_path = work / 'report.json'
    rewrite_cmd = [sys.executable, '-B', str(HERE / 'rewrite_app.py'),
                   str(decrypted_app), str(rewritten_root),
                   '--compat', args.compat,
                   '--compat-lib', str(args.compat_lib),
                   '--catalog', str(catalog_path),
                   '--missing', str(missing_path),
                   '--overlay', str(overlay_path),
                   '--unavailable', str(unavailable_path),
                   '--report', str(report_path)]
    if args.forced.is_file():
        rewrite_cmd += ['--forced', str(args.forced)]
    for extra in args.extra_dylib:
        rewrite_cmd += ['--extra-dylib', extra]
    if modern:
        for old, new in modern['map'].items():
            rewrite_cmd += ['--map-dylib', '%s=%s' % (old, new)]
        # The ported SwiftUICore must load before anything that drags in the system SwiftUI (SafariServices,
        # overlays): the Swift runtime finds types by name in image load order.
        core = modern['map']['/System/Library/Frameworks/SwiftUICore.framework/SwiftUICore']
        rewrite_cmd += ['--executable-dylib', core]
    r = subprocess.run(rewrite_cmd, capture_output=True, text=True, cwd=ROOT)
    (work / 'rewrite.log').write_text(r.stdout + r.stderr)
    if r.returncode != 0:
        sys.stderr.write(r.stdout[-4000:] + r.stderr[-4000:])
        raise SystemExit(f'rewrite_app.py failed ({r.returncode}); see {work / "rewrite.log"}')
    rewritten_app = rewritten_root / decrypted_app.name
    print('Rewrote and signed:', rewritten_app, flush=True)
    for line in r.stdout.splitlines()[-3:]:
        print('  ' + line)

    # 4. Work out changed files.
    changed = []
    added = []
    for dp, _dns, fns in os.walk(rewritten_app):
        for fn in fns:
            p = Path(dp) / fn
            if p.is_symlink():
                continue
            rel = str(p.relative_to(rewritten_app))
            old = decrypted_app / rel
            if not old.exists():
                added.append(rel)
            elif sha256_file(old) != sha256_file(p):
                changed.append(rel)
    # The only files the rewriter may add are the iOS 16 framework copies inside widget extensions.
    unexpected = [rel for rel in added if '.appex/Frameworks/' not in rel]
    if unexpected:
        raise SystemExit(f'rewriter added files without deploy support: {unexpected}')
    if not changed:
        print('No files changed; nothing to deploy.')
        return 0
    changed.sort()
    added.sort()
    deploy = changed + added
    added_dirs = sorted({rel.split('.appex/Frameworks/')[0] + '.appex/Frameworks' for rel in added})
    (work / 'changed-files.txt').write_text('\n'.join(deploy) + '\n')
    local_hashes = {rel: sha256_file(rewritten_app / rel) for rel in deploy}
    (work / 'new-hashes.json').write_text(json.dumps(local_hashes, indent=1))

    # Build patch tar (only regular files, no mac metadata).
    patch_tar = work / 'rewrite-files.tar'
    tar_cmd = ['tar', '--no-xattrs', '--no-mac-metadata', '-cf', str(patch_tar),
               '-T', str(work / 'changed-files.txt')]
    env = dict(os.environ, COPYFILE_DISABLE='1')
    subprocess.run(tar_cmd, cwd=rewritten_app, check=True, env=env)
    print(f'Prepared {len(deploy)} changed and added files ({patch_tar.stat().st_size / 1048576:.1f} MiB) at {patch_tar}', flush=True)

    if not args.deploy:
        print('Dry run only. Re-run with --deploy to replace the installed files (backup is saved first).')
        return 0

    # Check/terminate running app.
    running = phone(f'ps -Aeo comm | grep -q {sh_quote("/" + execname + "$")}', check=False).returncode == 0
    if running:
        if not args.kill:
            raise SystemExit(f'{execname} is running; close it or pass --kill')
        phone(f'killall {sh_quote(execname)} 2>/dev/null || true')
        time.sleep(1)

    list_bytes = ('\n'.join(changed) + '\n').encode()
    # Backup originals from the phone before replacing anything.
    # Keep the first backup: it is the only copy of the Store files once an
    # already-rewritten app is rewritten again.
    backup_tar = work / 'backup-original.tar'
    if backup_tar.exists():
        backup_tar = work / time.strftime('backup-%Y%m%d-%H%M%S.tar')
    r = subprocess.run([str(PHONE), f'cd {sh_quote(app)} && tar --no-xattrs -cf - -T -'],
                       input=list_bytes, capture_output=True)
    if r.returncode != 0:
        raise SystemExit('backup failed: ' + r.stderr.decode(errors='replace')[:1000])
    backup_tar.write_bytes(r.stdout)
    with tarfile.open(backup_tar) as tf:
        names = set(tf.getnames())
        missing_backup = [x for x in changed if x not in names and './' + x not in names]
        if missing_backup:
            raise SystemExit(f'backup tar incomplete: {missing_backup[:5]}')
    print(f'Backup saved: {backup_tar} ({backup_tar.stat().st_size / 1048576:.1f} MiB)', flush=True)

    # Deploy patch tar and restore _installd ownership.
    r = subprocess.run([str(PHONE), f'set -eu; cd {sh_quote(app)}; tar --no-same-owner -xf -'],
                       input=patch_tar.read_bytes(), capture_output=True)
    if r.returncode != 0:
        raise SystemExit('deploy failed: ' + r.stderr.decode(errors='replace')[:1000])
    list_bytes = ('\n'.join(deploy) + '\n').encode()
    phone(f'set -eu; cd {sh_quote(app)}; while IFS= read -r f; do '
          f'chown _installd:_installd "$f"; done', input_bytes=list_bytes)
    for directory in added_dirs:
        phone(f'chown -R _installd:_installd {sh_quote(app + "/" + directory)}')

    # Verify installed hashes.
    verify_script = (f'set -eu; cd {sh_quote(app)}; while IFS= read -r f; do '
                     f'sha256sum "$f"; done')
    verify_text = phone_text(verify_script, input_bytes=list_bytes)
    got_hashes = {}
    for line in verify_text.splitlines():
        if len(line) > 66 and line[64:66] == '  ':
            got_hashes[line[66:]] = line[:64]
    bad = [rel for rel, h in local_hashes.items() if got_hashes.get(rel) != h]
    if bad:
        raise SystemExit(f'hash verification failed for {bad[:5]}; backup is {backup_tar}')
    (work / 'deploy.json').write_text(json.dumps({
        'bundle_id': bundle_id, 'app': app, 'changed': changed, 'added': added,
        'new_hashes': local_hashes, 'backup': str(backup_tar),
        'deployed_at': time.strftime('%Y-%m-%dT%H:%M:%SZ', time.gmtime()),
    }, indent=1))
    print(f'Deployed and verified {len(deploy)} files in {app}.')
    print(f'Rollback: local/takeover/phone \'cd {app} && tar -xf -\' < {backup_tar}')
    if added_dirs:
        print('  then remove the added widget copies: ' + ', '.join(added_dirs))
    return 0


if __name__ == '__main__':
    sys.exit(main())
