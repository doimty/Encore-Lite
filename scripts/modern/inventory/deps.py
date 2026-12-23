"""Dependents: images that link SwiftUI (iOS 27) / images that must never load (iOS 16)."""
import re

import common as c
import policy

_cache = {}


def importers(tag, path):
    """Direct importers (DSC dylibs only) of `path`, cached on disk."""
    f = c.CACHE + '/importers%s.json' % tag
    if tag not in _cache:
        _cache[tag] = c.load_json(f, {}) or {}
    if path not in _cache[tag]:
        _cache[tag][path] = c.dsc_importers(c.DSC27 if tag == '27' else c.DSC16, path)
        c.dump_json(f, _cache[tag])
    return _cache[tag][path]


def scope_of(path):
    if re.match(r'^/System/Library/Frameworks/_[^/]+\.framework/', path) or \
       re.match(r'^/System/Library/PrivateFrameworks/_[^/]+_(SwiftUI|UIKit)\.framework/', path) or \
       re.match(r'^/usr/lib/swift/libswift\w+\.dylib$', path) or path.startswith('/usr/lib/swift/'):
        return 'overlay'
    m = re.match(r'^/System/Library/Frameworks/([^/]+)\.framework/([^/]+)$', path)
    if m and m.group(1) == m.group(2):
        return 'public-framework'
    if re.match(r'^/System/Library/PrivateFrameworks/([^/]+)\.framework/([^/]+)$', path):
        return 'private-framework'
    return 'other'     # plugins, bundles, extension executables, nested frameworks


SW = '/System/Library/Frameworks/SwiftUI.framework/SwiftUI'
SWC = '/System/Library/Frameworks/SwiftUICore.framework/SwiftUICore'
AG = '/System/Library/PrivateFrameworks/AttributeGraph.framework/AttributeGraph'


def ios27_dependents(ported_tier1, max_calls=400):
    """Images linking the seeds directly, plus the public/overlay images that link those (transitively)."""
    direct = {}
    for s in (SW, SWC, AG):
        for x in importers('27', s):
            direct.setdefault(x, {'links': [], 'via': ''})['links'].append(c.leaf(s))
    out = {}
    for x, v in direct.items():
        if x in ported_tier1:
            continue
        out[x] = {'depth': 1, 'links': v['links'], 'via': ''}
    frontier = [x for x in out if scope_of(x) in ('public-framework', 'overlay')]
    calls = 0
    while frontier and calls < max_calls:
        nxt = []
        for p in frontier:
            calls += 1
            for q in importers('27', p):
                if q in ported_tier1 or q in out:
                    continue
                out[q] = {'depth': out[p]['depth'] + 1, 'links': [], 'via': c.leaf(p)}
                if scope_of(q) in ('public-framework', 'overlay'):
                    nxt.append(q)
        frontier = nxt
    return out


def ios16_never_load(twins, transitive_roots, max_calls=900):
    """iOS 16 images that link an iOS 16 twin of a ported image (SwiftUI first), plus transitive importers."""
    res = {}
    # direct: every ported image that has an iOS 16 twin
    for tw in twins:
        for x in importers('16', tw):
            r = res.setdefault(x, {'depth': 1, 'links': [], 'via': ''})
            r['links'].append(c.leaf(tw))
    # transitive: anything that links an image that (transitively) links SwiftUI16 / AG16 / twins
    frontier = [x for x in res if set(res[x]['links']) & {c.leaf(t) for t in transitive_roots}]
    calls = 0
    while frontier and calls < max_calls:
        nxt = []
        for p in frontier:
            calls += 1
            for q in importers('16', p):
                if q in res:
                    continue
                res[q] = {'depth': res[p]['depth'] + 1, 'links': [], 'via': c.leaf(p)}
                nxt.append(q)
        frontier = nxt
    return res
