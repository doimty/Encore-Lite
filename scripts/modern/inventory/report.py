"""Clustering, summaries and the human report."""
import collections
import os
import re

import common as c
import policy


def missing_only(rows):
    return [r for r in rows if not r['ios16_exports']]


def build_clusters(rows):
    groups = collections.defaultdict(list)
    for r in missing_only(rows):
        groups[(r['cluster'], r['provider_leaf'])].append(r)
    out = []
    for (cl, prov), rs in groups.items():
        kinds = collections.Counter(r['kind'] for r in rs)
        diff, note = policy.estimate(cl, prov, rs)
        out.append({'cluster': cl, 'provider': prov, 'n_symbols': len(rs), 'n_missing': len(rs),
                    'kinds': ' '.join('%s=%d' % kv for kv in kinds.most_common(4)),
                    'difficulty': diff, 'note': note,
                    'examples': [(r['demangled'] or r['symbol'])[:90] for r in rs[:3]]})
    out.sort(key=lambda x: -x['n_symbols'])
    return out


def build_summary(cl, ported1, rows1, absent1, unbound1, rows2, absent2, unbound2, tier2_ported, dep_rows, n16,
                  clusters):
    miss = missing_only(rows1)
    s = {
        'ported_tier1': [c.leaf(p) for p in ported1],
        'n_decided_images': len(cl.decision),
        'seam_rows_total': len(rows1),
        'seam_rows_missing_on_ios16': len(miss),
        'seam_by_provider_missing': dict(collections.Counter(r['provider_leaf'] for r in miss).most_common()),
        'seam_by_provider_total': dict(collections.Counter(r['provider_leaf'] for r in rows1).most_common()),
        'seam_by_kind_missing': dict(collections.Counter(r['kind'] for r in miss).most_common()),
        'seam_by_kind_total': dict(collections.Counter(r['kind'] for r in rows1).most_common()),
        'absent_unported_rows': len(absent1),
        'absent_unported_by_provider': dict(collections.Counter(r['provider_leaf'] for r in absent1).most_common()),
        'unbound_rows': len(unbound1),
        'difficulty_missing': dict(collections.Counter(
            d for cl_ in clusters for d in [cl_['difficulty']] * cl_['n_symbols']).most_common()),
        'tier2_ported': [c.leaf(p) for p in tier2_ported],
        'tier2_seam_rows': len(rows2), 'tier2_seam_missing': len(missing_only(rows2)),
        'dependents_ios27_total': len(dep_rows),
        'dependents_ios27_by_scope': dict(collections.Counter(r['scope'] for r in dep_rows)),
        'ios16_never_load_total': len(n16),
        'ios16_never_load_direct': sum(1 for r in n16 if r['depth'] == 1),
    }
    return s


def write_report(*a, **k):      # filled in below once the numbers are known
    from report_md import write_report as w
    return w(*a, **k)
