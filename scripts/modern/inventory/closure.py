"""Port closure: fixpoint over the iOS 27 load graph starting at the seeds."""
import collections

import common as c
import policy

PORT_STATUSES = ('seed', 'port', 'port-daemon-stub')


def resolve_imports(info):
    """[(name, provider_path, weak)] using the image's own ordinal table."""
    deps = [tuple(x) for x in info['deps']]
    return [(n, c.resolve_ordinal(deps, o), bool(w)) for n, o, w in info['imports']]


class Closure:
    def __init__(self, seeds=None, log=print):
        self.seeds = list(seeds or policy.SEEDS)
        self.log = log
        self.info = {}          # path -> image_info
        self.decision = {}      # path -> dict(status, category, reason, ...)
        self.baseline = c.ios16_baseline()
        self.imports = {}       # path -> resolved import list
        self.rounds = 0
        self.images27 = set(c.images27())
        self.advisory_never16 = None   # tier 2: only port present-on-iOS16 images that link iOS 16 SwiftUI

    # -- facts ------------------------------------------------------------
    def get(self, path):
        if path not in self.info:
            self.log('  extract %s' % path)
            self.info[path] = c.image_info(c.DSC27, path)
        return self.info[path]

    def ported(self):
        return [p for p, d in self.decision.items() if d['status'] in PORT_STATUSES]

    def metrics(self, dep):
        """Symbols imported from `dep` by the currently ported images vs iOS 16 exports."""
        eq = c.ios16_equiv(dep)
        ex = c.ios16_exports_via(eq) if eq else None
        total, missing, importers = set(), set(), set()
        for p in self.ported():
            if p == dep:
                continue
            for n, prov, w in self.imports_of(p):
                if prov == dep:
                    total.add(n)
                    importers.add(p)
                    if ex is None or n not in ex:
                        missing.add(n)
        return {'ios16_path': eq, 'imported': len(total), 'missing': len(missing),
                'importers': sorted(importers)}

    def imports_of(self, path):
        if path not in self.imports:
            self.imports[path] = resolve_imports(self.get(path))
        return self.imports[path]

    # -- decision ---------------------------------------------------------
    def decide(self, dep, prev=None):
        m = policy.match_keep(dep)
        eq = c.ios16_equiv(dep)
        if dep not in self.images27:
            return {'path': dep, 'ios16_path': eq, 'on_ios16': bool(eq), 'in_ios16_baseline': False,
                    'status': 'unavailable', 'category': 'not-in-ios27-cache',
                    'reason': 'linked by a ported image but not in the iOS 27 cache (internal/optional image); '
                              'dyld would skip it if weak'}
        base = {'path': dep, 'ios16_path': eq, 'on_ios16': bool(eq), 'in_ios16_baseline': (eq or dep) in self.baseline}
        if m:
            cat, why = m
            return dict(base, status='keep', category=cat, reason=why)
        info = self.get(dep)
        strength, ev = policy.ipc_strength(info)
        base['ipc'] = strength
        base['ipc_evidence'] = ev[:12]
        mt = self.metrics(dep)
        base['metrics'] = {k: v for k, v in mt.items() if k != 'importers'}
        if not eq:
            if strength == 'strong':
                return dict(base, status='port-daemon-stub', category='absent-on-ios16-daemon-facing',
                            reason='absent on iOS 16 and its code creates XPC/mach connections: port it and stub '
                                   'or fail-soft the daemon calls')
            return dict(base, status='port', category='absent-on-ios16-inprocess',
                        reason='absent from the iOS 16 cache, no daemon connection evidence: must be ported')
        if strength == 'strong':
            return dict(base, status='keep', category='daemon-facing',
                        reason='present on iOS 16 and creates XPC/mach connections (%s)' % ', '.join(ev[:3]))
        if mt['missing'] == 0:
            return dict(base, status='keep', category='ios16-sufficient',
                        reason='iOS 16 build exports all %d symbols the ported images import' % mt['imported'])
        if mt['missing'] <= policy.SEAM_MAX:
            return dict(base, status='keep', category='few-missing-seam',
                        reason='iOS 16 build lacks only %d of %d imported symbols: cheaper to implement them in the '
                               'seam than to port the image' % (mt['missing'], mt['imported']))
        if base['in_ios16_baseline']:
            return dict(base, status='keep', category='dual-load-hazard',
                        reason='in-process, but loaded by every UIKit app on iOS 16 (second copy would dual-load '
                               'ObjC classes/state); %d of %d imports are missing on iOS 16 -> seam'
                               % (mt['missing'], mt['imported']))
        if self.advisory_never16 is not None and eq not in self.advisory_never16:
            return dict(base, status='keep', category='advisory-seam',
                        reason='tier-2 (advisory): iOS 16 build exists and does not link iOS 16 SwiftUI; kept, '
                               'its %d missing symbols become seam instead of widening the port set' % mt['missing'])
        return dict(base, status='port', category='ios16-lacks-imports',
                    reason='in-process, not loaded by a stock UIKit app; iOS 16 build lacks %d of %d imported symbols'
                           % (mt['missing'], mt['imported']))

    def run(self):
        for s in self.seeds:
            self.decision[s] = {'path': s, 'status': 'seed', 'category': 'seed', 'reason': 'task root',
                                'on_ios16': bool(c.ios16_equiv(s)), 'ios16_path': c.ios16_equiv(s)}
        return self.run_existing()

    def run_existing(self):
        """Fixpoint over self.decision (already containing the seeds)."""
        self.rounds = 0
        while True:
            self.rounds += 1
            changed = False
            # discover undecided deps of every ported image
            for x in list(self.ported()):
                for kind, dep in self.get(x)['deps']:
                    if dep not in self.decision:
                        self.decision[dep] = self.decide(dep)
                        changed = True
            # re-evaluate kept, evidence-based decisions: the ported set only grows, so keep -> port only
            for dep, d in list(self.decision.items()):
                if d['status'] == 'keep' and d['category'] in ('ios16-sufficient', 'dual-load-hazard', 'few-missing-seam',
                                                              'advisory-seam'):
                    nd = self.decide(dep)
                    if nd['status'] != 'keep':
                        self.decision[dep] = nd
                        changed = True
                    else:
                        self.decision[dep] = nd      # refreshed metrics
            if not changed:
                break
        return self.decision
