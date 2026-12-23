#!/usr/bin/env python3
"""EncoreModern port inventory generator.

usage: python3 -B scripts/modern/inventory/gen_inventory.py [--keep-work] [--no-tier2]

Reads the iOS 27 dyld shared cache (arm64e), the iOS 16 cache and the iOS 16 export
lists (read-only), extracts each needed image into build/modern/inventory/work only
long enough to parse its nlist/load commands, and writes machine-readable results to
build/modern/inventory/ and the human report to docs/modern/inventory.md.
Apple bytes never leave build/modern/ or /tmp; the work dir is removed at the end.
"""
import collections
import csv
import json
import os
import shutil
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import common as c       # noqa: E402
import closure           # noqa: E402
import deps              # noqa: E402
import policy            # noqa: E402
import seam              # noqa: E402
import report            # noqa: E402


def log(*a):
    print(time.strftime('%H:%M:%S'), *a, flush=True)


def write_csv(path, rows, fields):
    with open(path, 'w', newline='') as f:
        w = csv.DictWriter(f, fieldnames=fields, extrasaction='ignore')
        w.writeheader()
        for r in rows:
            r = dict(r)
            for k, v in list(r.items()):
                if isinstance(v, (list, tuple)):
                    r[k] = ';'.join(str(x) for x in v)
            w.writerow(r)


SEAM_FIELDS = ['symbol', 'provider', 'defined_in', 'kind', 'kind_group', 'demangled', 'ios16_exports', 'ios16_provider_path',
               'ios16_elsewhere', 'n_importers', 'importers', 'weak_everywhere', 'cluster', 'section',
               'provider_status', 'tier']


def decide_dependent(cl, path, twin_links_sw16, meta):
    """Tier-2 decision for an iOS 27 public framework / overlay that links SwiftUI."""
    info = cl.get(path)
    strength, ev = policy.ipc_strength(info)
    eq = c.ios16_equiv(path)
    base = {'path': path, 'ios16_path': eq, 'on_ios16': bool(eq), 'ipc': strength, 'ipc_evidence': ev[:12],
            'in_ios16_baseline': (eq or path) in cl.baseline, 'tier': 2, 'scope': deps.scope_of(path),
            'ios16_twin_links_swiftui': bool(eq and eq in twin_links_sw16)}
    stub = 'port-daemon-stub' if strength == 'strong' else 'port'
    if not eq:
        return dict(base, status=stub, category='dependent-new-in-ios27',
                    reason='absent on iOS 16; links SwiftUI' + ('; creates XPC/mach connections -> stub or fail soft'
                                                                if strength == 'strong' else ''))
    if base['ios16_twin_links_swiftui']:
        return dict(base, status=stub, category='dependent-replaces-ios16-swiftui-linker',
                    reason='iOS 16 build links iOS 16 SwiftUI (would create a second SwiftUI); must be replaced'
                           + ('; creates XPC/mach connections -> daemon calls need a stub/shim' if strength == 'strong' else ''))
    return dict(base, status='keep', category='dependent-ios16-twin-ok',
                reason='iOS 16 build does not link SwiftUI, so it can stay; iOS 27-only SwiftUI-facing API of this '
                       'framework is an API gap, not a conflict')


def main():
    keep_work = '--keep-work' in sys.argv
    tier2 = '--no-tier2' not in sys.argv
    os.makedirs(c.OUT, exist_ok=True)
    os.makedirs(c.CACHE, exist_ok=True)
    os.makedirs(os.path.dirname(c.DOC), exist_ok=True)
    t0 = time.time()

    # ---- 1. port closure (tier 1) -----------------------------------------
    log('tier-1 closure')
    cl = closure.Closure(log=lambda *a: None)
    cl.run()
    ported1 = cl.ported()
    log('  ported:', len(ported1), 'decided:', len(cl.decision), 'rounds', cl.rounds)

    # ---- 2. dependents ------------------------------------------------------
    log('iOS 27 dependents')
    dep27 = deps.ios27_dependents(set(ported1))
    log('  %d images link the seeds (transitively through public frameworks)' % len(dep27))
    twins = [cl.decision[p]['ios16_path'] for p in ported1 if cl.decision[p].get('ios16_path')]
    log('iOS 16 images that link iOS 16 twins of ported images')
    never16 = deps.ios16_never_load(twins, [deps.SW, deps.AG])
    sw16_linkers = set(never16)
    log('  %d images (direct+transitive)' % len(never16))

    # ---- 3. tier 2: ported dependents and their forward closure -------------------
    cl2 = None
    dep_rows = []
    tier2_ported = []
    if tier2:
        log('tier-2 dependents (public frameworks / overlays)')
        cands = [p for p in dep27 if deps.scope_of(p) in ('public-framework', 'overlay')]
        extra = {}
        cl2 = closure.Closure(log=lambda *a: None)
        cl2.decision = {p: dict(d) for p, d in cl.decision.items()}
        cl2.advisory_never16 = set(never16)
        for p in cands:
            try:
                extra[p] = decide_dependent(cl2, p, sw16_linkers, dep27[p])
            except Exception as e:      # an image we cannot extract: record, keep going
                extra[p] = {'path': p, 'status': 'error', 'category': 'extract-failed', 'reason': str(e)[:200],
                            'on_ios16': bool(c.ios16_equiv(p)), 'ios16_path': c.ios16_equiv(p), 'tier': 2}
        for p, d in extra.items():
            cl2.decision[p] = d
        cl2.run_existing()
        tier2_ported = [p for p in cl2.ported() if p not in set(ported1)]
        log('  tier-2 ported:', len(tier2_ported))
        t2rows = []
        for p in tier2_ported:
            d = cl2.decision[p]
            blocked = sorted({c.leaf(q) for k, q in cl2.get(p)['deps']
                              if cl2.decision.get(q, {}).get('status') == 'keep'
                              and cl2.decision[q].get('ios16_path') in sw16_linkers})
            t2rows.append({'path': p, 'name': c.leaf(p), 'status': d['status'], 'category': d['category'],
                           'reason': d['reason'], 'scope': deps.scope_of(p), 'on_ios16': d.get('on_ios16'),
                           'ios16_twin_links_swiftui': d.get('ios16_twin_links_swiftui', ''),
                           'ipc': d.get('ipc', ''), 'ipc_evidence': d.get('ipc_evidence', []),
                           'blocked_by_kept_ios16_swiftui_linkers': blocked})
        c.dump_json(c.OUT + '/closure_tier2.json', t2rows)
        write_csv(c.OUT + '/closure_tier2.csv', t2rows,
                  ['path', 'name', 'status', 'category', 'scope', 'on_ios16', 'ios16_twin_links_swiftui', 'ipc',
                   'blocked_by_kept_ios16_swiftui_linkers', 'reason'])

    # per-dependent forward cost: extra ported images reachable from each ported dependent
    reach_cost = {}
    if cl2:
        pset = set(cl2.ported())
        t1 = set(ported1)

        def reach(p):
            seen, st = set(), [p]
            while st:
                x = st.pop()
                if x in seen:
                    continue
                seen.add(x)
                for k, q in cl2.get(x)['deps']:
                    if q in pset and q not in seen:
                        st.append(q)
            return seen
        for p in dep27:
            if p in pset:
                r = reach(p) - t1 - {p}
                reach_cost[p] = {
                    'extra_images': len(r),
                    'extra_daemon_stub': sum(1 for q in r if cl2.decision[q]['status'] == 'port-daemon-stub'),
                    'extra_names': sorted(c.leaf(q) for q in r)[:12]}

    for p, v in dep27.items():
        d = (cl2.decision.get(p) if cl2 else None) or {}
        rc = reach_cost.get(p, {})
        dep_rows.append({'path': p, 'name': c.leaf(p), 'scope': deps.scope_of(p), 'depth': v['depth'],
                         'links': v['links'], 'via': v['via'],
                         'on_ios16': bool(c.ios16_equiv(p)), 'ios16_path': c.ios16_equiv(p) or '',
                         'ios16_twin_links_swiftui': bool(c.ios16_equiv(p) and c.ios16_equiv(p) in sw16_linkers),
                         'status': d.get('status', ''), 'category': d.get('category', ''),
                         'ipc': d.get('ipc', ''), 'reason': d.get('reason', ''),
                         'extra_images': rc.get('extra_images', ''), 'extra_daemon_stub': rc.get('extra_daemon_stub', ''),
                         'extra_names': rc.get('extra_names', [])})

    # ---- 4. seam tables -------------------------------------------------------------
    log('tier-1 seam')
    rows1, absent1, unbound1 = seam.build(cl, ported1, None, 'tier1')
    rows2 = absent2 = unbound2 = []
    if cl2 and tier2_ported:
        log('tier-2 seam')
        rows2, absent2, unbound2 = seam.build(cl2, tier2_ported, None, 'tier2')

    # ---- 5. outputs -----------------------------------------------------------------
    log('writing outputs')
    closure_rows = []
    for p, d in sorted(cl.decision.items(), key=lambda kv: (kv[1]['status'], kv[0])):
        info = cl.info.get(p) or {}
        closure_rows.append({
            'path': p, 'name': c.leaf(p), 'status': d['status'], 'category': d['category'], 'reason': d['reason'],
            'on_ios16': d.get('on_ios16'), 'ios16_path': d.get('ios16_path') or '',
            'in_ios16_baseline': d.get('in_ios16_baseline', ''),
            'ipc': d.get('ipc', ''), 'ipc_evidence': d.get('ipc_evidence', []),
            'imported_by_ported': (d.get('metrics') or {}).get('imported', ''),
            'missing_on_ios16': (d.get('metrics') or {}).get('missing', ''),
            'n_imports': len(info.get('imports', [])) if p in cl.info and d['status'] in closure.PORT_STATUSES else '',
            'deps': [k + ':' + q for k, q in info.get('deps', [])] if d['status'] in closure.PORT_STATUSES else [],
            'svc_strings': info.get('svc_strings', []) if d['status'] in closure.PORT_STATUSES else [],
            'dlopen_paths': info.get('dlopen_paths', []) if d['status'] in closure.PORT_STATUSES else [],
        })
    c.dump_json(c.OUT + '/closure.json', closure_rows)
    write_csv(c.OUT + '/closure.csv', closure_rows,
              ['path', 'name', 'status', 'category', 'reason', 'on_ios16', 'ios16_path', 'in_ios16_baseline', 'ipc',
               'ipc_evidence', 'imported_by_ported', 'missing_on_ios16', 'n_imports'])

    write_csv(c.OUT + '/seam.csv', rows1, SEAM_FIELDS)
    c.dump_json(c.OUT + '/seam.json', rows1)
    missing1 = [r for r in rows1 if not r['ios16_exports']]
    write_csv(c.OUT + '/seam_missing.csv', missing1, SEAM_FIELDS)
    write_csv(c.OUT + '/seam_absent_unported.csv', absent1, SEAM_FIELDS)
    write_csv(c.OUT + '/seam_unbound.csv', unbound1, SEAM_FIELDS)
    if rows2 or absent2 or unbound2:
        write_csv(c.OUT + '/seam_tier2.csv', rows2 + absent2 + unbound2, SEAM_FIELDS)

    write_csv(c.OUT + '/dependents_ios27.csv', dep_rows,
              ['path', 'name', 'scope', 'depth', 'links', 'via', 'on_ios16', 'ios16_path', 'ios16_twin_links_swiftui',
               'status', 'category', 'ipc', 'extra_images', 'extra_daemon_stub', 'extra_names', 'reason'])
    c.dump_json(c.OUT + '/dependents_ios27.json', dep_rows)
    n16 = []
    for p, v in sorted(never16.items(), key=lambda kv: (kv[1]['depth'], kv[0])):
        n16.append({'path': p, 'name': c.leaf(p), 'scope': deps.scope_of(p), 'depth': v['depth'],
                    'links': v['links'], 'via': v['via'], 'in_ios16_baseline': p in cl.baseline})
    write_csv(c.OUT + '/ios16_never_load.csv', n16, ['path', 'name', 'scope', 'depth', 'links', 'via', 'in_ios16_baseline'])
    c.dump_json(c.OUT + '/ios16_never_load.json', n16)

    # clusters + summary
    clusters = report.build_clusters(rows1)
    write_csv(c.OUT + '/clusters.csv', clusters,
              ['cluster', 'provider', 'n_symbols', 'n_missing', 'kinds', 'difficulty', 'note', 'examples'])
    summary = report.build_summary(cl, ported1, rows1, absent1, unbound1, rows2, absent2, unbound2, tier2_ported,
                                   dep_rows, n16, clusters)
    c.dump_json(c.OUT + '/summary.json', summary)
    report.write_report(c.DOC, cl, cl2, ported1, tier2_ported, rows1, absent1, unbound1, rows2, absent2, unbound2,
                        dep_rows, n16, clusters, summary)

    if not keep_work and os.path.isdir(c.WORK):
        shutil.rmtree(c.WORK, ignore_errors=True)
    log('done in %.0fs' % (time.time() - t0))


if __name__ == '__main__':
    main()
