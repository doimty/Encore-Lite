#!/usr/bin/env python3
"""Step 2/3: classify every missing symbol (missing.json) and attach the best source of an implementation.

Inputs : build/modern/swiftrt/{missing.json, closure-*.json, islands.json, remap-candidates.json, proto/verify.json}
Output : build/modern/swiftrt/classified.json, summary table on stdout (used for docs/modern/swift-runtime.md)

kind    : what the symbol is (mangling suffix)
domain  : which Swift feature it belongs to
source  : recommended provider  A = harvest Apple iOS 27 code, B = compile swift-6.4.2 open source,
          C = hand-written (shims style), R = rewriter action only (no code), N = weak-link to NULL (runtime tolerates)
a_status: result of the iOS 27 closure analysis (closure.py) for code symbols
proto   : exported by the prototype dylib (proto/build_proto.py), i.e. built and verified by name
"""
import collections, json, re, subprocess, sys
from pathlib import Path
ROOT = str(Path(__file__).resolve().parents[3])
B = ROOT + '/build/modern/swiftrt'
miss = json.load(open(B + '/missing.json'))
closure = {}
for lib in ('libswiftCore', 'libswift_Concurrency', 'libswiftObservation', 'libswiftSynchronization'):
    try:
        closure[lib] = json.load(open(f'{B}/closure-{lib}.json'))
    except FileNotFoundError:
        closure[lib] = {}
islands = json.load(open(B + '/islands.json'))
remap = json.load(open(B + '/remap-candidates.json'))
try:
    proto = set(json.load(open(B + '/proto/verify.json'))['exports'])
except FileNotFoundError:
    proto = set()

SUFFIX = [('Tq', 'protocol method descriptor'), ('Tl', 'associated type descriptor'), ('Tn', 'associated conformance descriptor'),
          ('Tb', 'base conformance descriptor'), ('Mn', 'nominal type descriptor'), ('Mp', 'protocol descriptor'),
          ('Mc', 'protocol conformance descriptor'), ('Ma', 'metadata accessor'), ('Tu', 'async function pointer')]

def kind(sym):
    if sym.startswith('__swift_FORCE_LOAD_'):
        return 'autolink force-load marker'
    if sym.startswith('_swift_'):
        return 'runtime entry point (C ABI)'
    if sym.startswith('_$') and sym.endswith(('Tq', 'Tl', 'Tn', 'Tb', 'Mn', 'Mp', 'Mc', 'Ma', 'Tu')):
        return dict(SUFFIX)[sym[-2:]]
    if re.search(r'Ts\d$|Tg\d$|Tf\d', sym):
        return 'generic specialization / prespecialization'
    return 'Swift function / accessor'

def domain(lib, sym, dem):
    if sym.startswith('__swift_FORCE_LOAD_'):
        return 'autolink force-load markers'
    if lib == 'libswiftCore':
        if '_swift_cvw_' in sym: return 'layout-string value witnesses (swift_cvw_*)'
        if 'getFixedArrayTypeMetadata' in sym or 'InlineArray' in sym: return 'InlineArray / Builtin.FixedArray (Swift 6.2)'
        if 'RangeSet' in sym or 'DiscontiguousSlice' in sym: return 'RangeSet / DiscontiguousSlice (Swift 6.0)'
        if 'Int128' in sym or 'Int128' in dem or 'UInt128' in sym: return 'Int128/UInt128 Codable requirements (Swift 6.0)'
        if '_createNewBuffer' in sym: return 'ContiguousArray prespecialization (Ts5)'
        if '_diagnoseUnavailableCodeReached' in sym: return 'misc stdlib function (@backDeployed)'
    if lib == 'libswift_Concurrency':
        if re.match(r'_\$s7Failure|_\$sScI', sym): return 'typed-throws AsyncSequence (Failure, next(isolation:))'
        if '_swift_task_' in sym or '_swift_job_' in sym: return 'task / executor runtime entry points'
        if 'withTaskExecutorPreference' in sym: return 'TaskExecutor API (Swift 6.0)'
        if re.match(r'_\$s(Sch|s19UnownedTaskExecutor)', sym): return 'TaskExecutor API (Swift 6.0)'
        if 'ExecutorJob' in sym or 'ScJ' in sym or re.match(r'_\$sSc[Ff]', sym): return 'Executor / SerialExecutor / Job requirements (5.9-6.3)'
    if lib == 'libswiftObservation': return 'Observations / tracking (Swift 6.2)'
    if lib == 'libswiftSynchronization': return 'Synchronization'
    if lib.startswith('libswift_Darwin'): return 'Darwin overlay re-split (same symbol, other provider)'
    if lib == 'libswiftSpatial': return 'Spatial retroactive conformance'
    return 'other'

REC = {
 'RangeSet / DiscontiguousSlice (Swift 6.0)': ('B', 'compile Apple core/{RangeSet,RangeSetRanges,DiscontiguousSlice}.swift (6.4.2) with -module-abi-name Swift (+1 line patch, 40-line helper shim); A is the fallback (closures 1-17 fns, PAC rewrite)'),
 'Int128/UInt128 Codable requirements (Swift 6.0)': ('C', 'trap-stub default implementations (iOS 16 has no Int128); requirement descriptors cannot exist outside the iOS 16 protocol descriptors -> weak-link to NULL (resilient witness tables skip NULL requirements)'),
 'InlineArray / Builtin.FixedArray (Swift 6.2)': ('B+C', 'declaration-only InlineArray compiled with -module-abi-name Swift (Mn/Ma) + hand port of swift_getFixedArrayTypeMetadata (verified against macOS 27 runtime); A rejected (197-function, 91 KB closure)'),
 'layout-string value witnesses (swift_cvw_*)': ('B', 'compile swift-6.4.2 BytecodeLayouts.cpp unmodified (6/7) + 4-line forward for allocateGenericValueMetadataWithLayoutString'),
 'ContiguousArray prespecialization (Ts5)': ('A', '6-function / 680-byte closure, all callees on iOS 16 or local; mirrors existing array_fix.o for Array<AnyObject>; needs _ContiguousArrayStorage<AnyObject> prespecialized metadata'),
 'misc stdlib function (@backDeployed)': ('C', 'one fatalError trampoline'),
 'autolink force-load markers': ('C', 'zero data word per marker'),
 'Observations / tracking (Swift 6.2)': ('B', 'compile Apple Observation module (6.4.2): all 9 names + 474 exports; replace shims/observation wholesale (layout of ObservationTracking must agree)'),
 'Darwin overlay re-split (same symbol, other provider)': ('R', 'symbol exists in iOS 16 libswiftDarwin: rewriter provider remap'),
 'Spatial retroactive conformance': ('B', 'one retroactive AdditiveArithmetic conformance compiled with -module-name Spatial (not prototyped)'),
 'task / executor runtime entry points': ('C', 'forward to iOS 16 swift_task_isCancelled / isCurrentExecutor / job_run (proven); swift_task_immediate and swift_task_deinitOnExecutor need hand design on swift_task_create/enqueue (A rejected: 30-48 function closures that depend on 6.x AsyncTask layout)'),
 'TaskExecutor API (Swift 6.0)': ('B/N', 'UnownedTaskExecutor Mn and withTaskExecutorPreference by B (proven, degraded semantics); the TaskExecutor protocol family needs a module literally named _Concurrency (Sc* mangling) or A data harvest (not proven)'),
 'Executor / SerialExecutor / Job requirements (5.9-6.3)': ('B/N', 'default implementations and job inits by B (proven); new requirement descriptors -> NULL (weak) plus legacy enqueue(UnownedJob) witness patch for Swift-6 executors'),
 'typed-throws AsyncSequence (Failure, next(isolation:))': ('N', 'requirement/assoc-type descriptors weak-linked to NULL; existing shims/mobile/AsyncIteratorNext.swift + AssociatedWitness.c already supply Failure=any Error and the default next(isolation:)'),
}

def a_status(lib, sym, k):
    c = closure.get(lib, {}).get(sym)
    if c is None or c.get('status') != 'ok':
        return 'data (descriptor/metadata): needs relocation-aware harvest or regeneration'
    ldata = {n for n in c.get('data_refs_new', [])}
    unnamed = c['data_refs'].get('unnamed', 0)
    if c['functions'] == 1 and not c['new_export_callees'] and not c['local_callees'] and not c['data_refs'] and not c['external_islands']:
        return 'A-leaf (pure code, no refs)'
    tag = []
    if ldata or unnamed or c['data_refs'].get('local') or c['data_refs'].get('new-export'): tag.append('+data')
    if c['external_islands']: tag.append('+externals')
    big = c['functions'] > 20
    return ('A-large (%d fn)' % c['functions'] if big else 'A-closed (%d fn)' % c['functions']) + ''.join(tag)

dem_in = []
rows = []
for lib, v in sorted(miss.items()):
    for s in sorted(v['missing']):
        rows.append((lib, s))
dem = subprocess.run(['xcrun', 'swift-demangle', '--simplified'], input='\n'.join(s for _, s in rows), capture_output=True, text=True).stdout.splitlines()
res = []
for (lib, s), d in zip(rows, dem):
    k = kind(s)
    dom = domain(lib, s, d)
    src, note = REC.get(dom, ('?', ''))
    if k in ('protocol method descriptor', 'associated type descriptor', 'associated conformance descriptor') and dom in (
            'Int128/UInt128 Codable requirements (Swift 6.0)', 'typed-throws AsyncSequence (Failure, next(isolation:))',
            'Executor / SerialExecutor / Job requirements (5.9-6.3)', 'TaskExecutor API (Swift 6.0)'):
        src, note = 'N', 'requirement added to a protocol that iOS 16 already has: weak-link to NULL'
        if s.startswith('_$sSch'):
            src, note = 'B*', 'requirement of the NEW protocol TaskExecutor: needs the real descriptor (module named _Concurrency stub, or A data harvest)'
    if s.startswith('_$sSch') and k in ('protocol descriptor', 'base conformance descriptor'):
        src, note = 'B*', 'new protocol TaskExecutor: needs the real descriptor (module named _Concurrency stub, or A data harvest)'
    if s in remap:
        src, note = 'R', 'exists in ' + ','.join(remap[s])
    res.append({'provider': lib, 'symbol': s, 'demangled': d if d != s else '', 'kind': k, 'domain': dom, 'source': src,
                'a_status': a_status(lib, s, k), 'proto': s in proto, 'note': note, 'sources': miss[lib]['missing'][s]})
json.dump(res, open(B + '/classified.json', 'w'), indent=1)

print('== by kind')
for k, n in collections.Counter(r['kind'] for r in res).most_common(): print('  %4d  %s' % (n, k))
print('== by domain (n, prototyped, recommended source)')
by = collections.defaultdict(list)
for r in res: by[r['domain']].append(r)
for d, rs in sorted(by.items(), key=lambda x: -len(x[1])):
    print('  %4d  %3d  %-4s %s' % (len(rs), sum(r['proto'] for r in rs), collections.Counter(r['source'] for r in rs).most_common(1)[0][0], d))
print('== by recommended source')
for s, n in collections.Counter(r['source'] for r in res).most_common(): print('  %4d  %s' % (n, s))
print('== code-symbol closure status (approach A)')
for s, n in collections.Counter(r['a_status'].split(' (')[0].split('+')[0] if r['a_status'].startswith('A-') else 'data' for r in res).most_common(): print('  %4d  %s' % (n, s))
code = [r for r in res if r['a_status'].startswith('A-')]
print('   code symbols:', len(code), '| closed without data refs/externals:', sum(1 for r in code if '+' not in r['a_status']),
      '| with data:', sum(1 for r in code if '+data' in r['a_status']), '| large(>20 fn):', sum(1 for r in code if 'A-large' in r['a_status']))
print('total', len(res), '| prototyped', sum(r['proto'] for r in res))
# external islands reached from the closures: are they on iOS 16?
names = sorted(set(islands.values()))
print('== distinct external callees of the closures:', len(names))

# Machine-readable lists for the relinker / rewriter (build/modern/swiftrt/lists/)
import os
L = B + '/lists'
os.makedirs(L, exist_ok=True)
def dump(name, rows):
    open(f'{L}/{name}', 'w').write(''.join(r + '\n' for r in sorted(set(rows))))
dump('weak-null.txt', [r['symbol'] for r in res if r['source'] == 'N'])                 # bind weak -> NULL
dump('provider-remap.txt', [f"{r['symbol']} {r['note'].split()[-1]}" for r in res if r['source'] == 'R'])
dump('provided-by-prototype.txt', [r['symbol'] for r in res if r['proto']])               # fold into EncoreApps16
dump('todo-unprototyped.txt', [f"{r['source']:4} {r['provider']:24} {r['symbol']}" for r in res
                               if not r['proto'] and r['source'] not in ('N', 'R')])
print('lists written to', L, {n: sum(1 for _ in open(f'{L}/{n}')) for n in os.listdir(L)})
