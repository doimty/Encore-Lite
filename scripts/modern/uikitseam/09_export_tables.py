#!/usr/bin/env python3
"""Flatten clusters.json / selectors.json / hooks.json into TSVs for review and for driving the seam generators.

Writes build/modern/uikitseam/:
  all_items.tsv        cluster, kind(swift|objc-class|c|selector|hook), lib, name, demangled/detail, uikit27_size, swiftui_ref_funcs, sample_referencing_function
  cluster_summary.tsv  per cluster counts
  sent_selectors.tsv   selectors SwiftUI/SwiftUICore actually load (xref'd) that iOS 16 lacks on the receiver
"""
import json
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
OUT = ROOT / 'build/modern/uikitseam'


def demangle(names):
    names = [n for n in names]
    if not names:
        return {}
    p = subprocess.run(['xcrun', 'swift-demangle', '--compact'], input='\n'.join(n[1:] if n.startswith('_$') else n for n in names),
                       capture_output=True, text=True)
    return dict(zip(names, p.stdout.splitlines()))


def main():
    c = json.load(open(OUT / 'clusters.json'))
    samples = {}
    for v in c.values():
        for s in v['symbols']:
            for f in s['ref_sample'][:1]:
                samples[f] = None
        for s in v['selectors']:
            for f in s['sent_sample'][:1]:
                samples[f] = None
    dm = demangle(list(samples))
    with open(OUT / 'all_items.tsv', 'w') as f:
        f.write('cluster\tkind\tlib\tname\tdetail\tuikit27_size\tswiftui_ref_funcs\tsample_referencing_function\n')
        for cid, v in sorted(c.items()):
            for s in v['symbols']:
                smp = dm.get(s['ref_sample'][0], s['ref_sample'][0]) if s['ref_sample'] else ''
                f.write('\t'.join([cid, s['kind'], s['lib'], s['symbol'], s['name'], str(s['size'] or ''), str(s['ref_funcs']), smp[:160]]) + '\n')
            for s in v['selectors']:
                smp = dm.get(s['sent_sample'][0], s['sent_sample'][0]) if s['sent_sample'] else ''
                f.write('\t'.join([cid, 'selector', 'UIKit', s['selector'], s['confidence'] + ' ' + ','.join(s['gap_classes'][:3]),
                                   '', str(s['sent_from']), smp[:160]]) + '\n')
            for h in v['hooks']:
                f.write('\t'.join([cid, 'hook', 'SwiftUI', h['selector'], h['class'] + ' < ' + h['super'], '', '', '']) + '\n')
    with open(OUT / 'cluster_summary.tsv', 'w') as f:
        f.write('cluster\tswift_syms\tobjc_classes\tc_syms\tother_lib_syms\tgap_selectors_high\tgap_selectors_sent\thooks\tswiftui_ref_funcs\tuikit27_bytes\n')
        for cid, v in sorted(c.items()):
            sy = v['symbols']
            f.write('\t'.join(map(str, [
                cid, sum(1 for s in sy if s['lib'] == 'UIKit' and s['kind'] == 'swift'),
                sum(1 for s in sy if s['lib'] == 'UIKit' and s['kind'].startswith('objc')),
                sum(1 for s in sy if s['lib'] == 'UIKit' and s['kind'] == 'c'),
                sum(1 for s in sy if s['lib'] != 'UIKit'),
                sum(1 for s in v['selectors'] if s['confidence'] == 'high'),
                sum(1 for s in v['selectors'] if s['sent_from'] and s['confidence'] != 'ambiguous'),
                len(v['hooks']), sum(s['ref_funcs'] for s in sy), sum(s['size'] or 0 for s in sy)])) + '\n')
    with open(OUT / 'sent_selectors.tsv', 'w') as f:
        f.write('selector\tconfidence\tcluster\tgap_classes\tnew_classes\tok_classes_count\tsent_from_funcs\tsample\n')
        for cid, v in sorted(c.items()):
            for s in v['selectors']:
                if s['sent_from']:
                    smp = dm.get(s['sent_sample'][0], s['sent_sample'][0]) if s['sent_sample'] else ''
                    f.write('\t'.join([s['selector'], s['confidence'], cid, ' '.join(s['gap_classes'][:4]), ' '.join(s['new_classes'][:3]),
                                       str(s['ok_count']), str(s['sent_from']), smp[:140]]) + '\n')
    print('wrote all_items.tsv cluster_summary.tsv sent_selectors.tsv')


main()
