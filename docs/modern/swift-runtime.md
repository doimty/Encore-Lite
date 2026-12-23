# Swift runtime / stdlib / Concurrency back-deployment for the iOS 27 SwiftUI family

Status: analysis and prototype, 20 December 2026. Nothing here touches the phone or the existing shims.
Everything is reproducible with `scripts/modern/swiftrt/run_all.sh`; generated data is in
`build/modern/swiftrt/` (Apple-derived bytes only there).

## 1. Result in numbers

* The iOS 27 `SwiftUI`, `SwiftUICore` and `AttributeGraph` import **144 symbols** (130 from the three
  images, 14 more only from the 13 rewritten apps) from the Swift runtime libraries that neither iOS 16 nor
  `EncoreApps16.dylib` (nor the overlay dylibs Encore already builds) provides:

  | provider | imported by the family | already on iOS 16 | already provided by Encore | **missing** |
  | --- | ---: | ---: | ---: | ---: |
  | libswiftCore | 1,853 | 1,739 | 20 | **94** |
  | libswift_Concurrency | 139 | 98 | 9 | **32** |
  | libswiftObservation (absent on iOS 16) | 26 | 0 | 17 | **9** |
  | libswiftSynchronization (absent) | 4 | 0 | 4 (`build/synchronization`) | 0 |
  | libswift_Darwin­Foundation1/2 (absent) | 3 | 0 | 1 | **2** (exist in iOS 16 `libswiftDarwin`) |
  | libswiftSpatial | 2 | 1 | 0 | **1** |
  | autolink force-load markers (Builtin_float, math, time, sys_time, unistd, VideoToolbox) | 6 | 0 | 0 | **6** |
  | all other `libswift*` (16 libraries: Dispatch, os, UTI, ObjectiveC, CoreFoundation, Accelerate, StringProcessing, …) | 153 | 153 | 0 | 0 |

  `libswift_StringProcessing` (2 imports), `libswiftRegexBuilder`, `libswiftDistributed` and
  `libswift_Builtin_float` (1 marker) need nothing beyond what is above.
* Of the 144: **101 are produced by the prototype dylib with exactly the right mangled names**
  (`build/modern/swiftrt/proto/nm-proof.txt`). 31 more are protocol-requirement descriptors that must be weak-bound
  to NULL, 2 are a provider remap, **10 are unprototyped** (see §6.2).
* Per source (recommended): **B 59, C 32, N (weak NULL) 31, B/N 10, B\* 6, B+C 3, R 2, A 1** (table in §3).
  Not one symbol needs to be a zero stand-in for a *behavioural* reason; the only degraded semantics are
  `withTaskExecutorPreference`, cancellation shields / executor-check flags, and `Task.immediate` (§7).
* Version: iOS 27.2's `libswiftCore` is **swiftlang 6.4.2.1.9** (`LC_SOURCE_VERSION`, `swiftlang_stdlib_Core`),
  the open-source tag **`swift-6.4.2-RELEASE`** exists and is what this work compiles; iOS 16.7's libswiftCore is
  `current-version 5.8.2` (Swift 5.7/5.8 runtime). Host: Apple Swift 6.4 (swiftlang-6.4.0.30.4), macOS 27 SDK.

## 2. How the lists were built

`scripts/modern/swiftrt/collect_missing.py` runs `nm -m -u` on the dumps in `/tmp/h27/x`, keeps every import
whose provider is a `libswift*` leaf, and subtracts (a) the iOS 16 export list (`rewrite_app.ios16_exports`),
(b) `nm -gU build/mobile/EncoreApps16.dylib`, (c) the overlays Encore already builds
(`build/synchronization/libswiftSynchronization.dylib`, `build/observation/libswiftObservation.dylib`,
`build/swift-darwin/*`). It adds the unresolved `libswift*` symbols of all `local/rewrite/*/missing.json`.
`scan_apps.py`/`app_summary.py` additionally scan every decrypted Mach-O of the 13 apps (see §2.1).
Output: `missing.json` (symbol -> sources). Any further image can be added by passing its dump path.

### 2.1 Apps

Two app sources feed the lists. (1) `local/rewrite/*/missing.json` (device probe of what stayed unresolved after
rewriting): these are the 18 app-sourced symbols in the 144 (14 only from apps: the 8 `Observations` symbols, the 5
force-load markers and `POSIXErrorCode.init(rawValue:)`). (2) `scan_apps.py` runs `nm -m -u` over every decrypted
Mach-O of the 13 apps (the originals, so symbols the rewriter already redirects or weak-links are counted too;
Duolingo's main binary and ChatGPT's framework exceed the 240 s `nm` timeout and are skipped). After subtracting iOS 16,
EncoreApps16 and the overlays, in the runtime libraries (framework overlays such as `libswiftAVFoundation` 23,
`libswiftCoreLocation` 28, `libswiftXPC` 11 are out of scope) the apps need **152 distinct symbols**: libswiftCore 92,
libswift_Concurrency 42, libswiftObservation 8, libswiftDarwin 6, `libswift_signal` 2, `libswiftCompatibilitySpan` 3
and 5 force-load markers. **98 are also in the family set, 54 are app-only** (`lists/app-only-runtime.txt`), so the union
is 198 symbols. The 54 app-only ones are the same kinds as in §3:

* the Swift 6.4 `Iterable` / `BorrowingIteratorProtocol` protocols (`BorrowingSequence.swift` in 6.4.2: 5 associated-type
  descriptors, protocol/base/requirement descriptors, dispatch thunks, `Iterable<>` extension members) -> B (compile the
  declarations) and N for the requirement descriptors that belong to existing protocols;
* `RangeSet.subtracting/isSubset(of:)/init<S>(_:)` (same three files, just export more), `EnumeratedSequence` collection
  conformance (6.2), `ContiguousArray._reserveCapacityImpl` specialization, `String._validate`, `UTF8Span` entries,
  `Unicode._CharacterRecognizer.==` -> B / A;
* runtime entry points: `swift_allocateMetadataPack`, `swift_allocateWitnessTablePack` (both are in the toolchain's
  `libswiftCompatibilityPacks.a`, platform-patchable, §4), `swift_conformsToProtocolCommon`,
  `swift_conformsToProtocolWithExecutionContext`, `swift_runtimeSupportsNoncopyableTypes` (return false/true constant),
  `__swift_exceptionPersonality`, `swift_task_add/removePriorityEscalationHandler` -> C;
* Concurrency API: `Task.escalatePriority`, `Task.startOnMainActor`, `GlobalActor.preconditionIsolated`,
  `globalConcurrentExecutor`, `Job.init`, `Executor.enqueue` descriptors, `TaskExecutor.asUnownedTaskExecutor` -> B / N;
* `libswiftCompatibilitySpan` (`Span`, `OutputSpan` descriptors/accessors: Apple's Span back-deployment library, not part
  of the iOS 27 shared cache; the toolchain's macOS/Catalyst build of §4 can be platform-patched and signed) and the `SIG_IGN` getter of `libswift_signal` (+ marker, `build/swift-signal`
  already exists).

### 2.2 Dependencies that `nm` does not show

dyld only sees imports. The family also names types that are looked up **by mangled name** at run time. The
descriptors that iOS 27 exports and iOS 16 lacks (81 total) and that the three images mention
(`hidden_types.py`): `ExecutorJob`, `Job`, `Int128`, `UInt128`, `MutableSpan`, `InlineArray`, `RangeSet(.Ranges)`,
`DiscontiguousSlice(.Index)`, `UnownedTaskExecutor`, `Mutex`, `_Cell`, `Atomic`, `ObservationRegistrar`,
`ObservationTracking(._AccessList)`, `Observable`, `__StaticArrayStorage`. The `InlineArray/RangeSet/Mutex/Observation/
__StaticArrayStorage` ones are covered by this work or by existing shims; `ExecutorJob`/`Job` (5.9) are not
imported but would be needed if anything reflects on them (`$ss11ExecutorJobVMn`, one declaration-only
compile, same recipe as InlineArray); `Int128`/`UInt128` (6.0) and `MutableSpan` (6.2) have no descriptor on
iOS 16 (Apple's `libswiftCompatibilitySpan.dylib` in the toolchain covers the Span family, see §4).
Because these are resolved through `swift_getTypeByMangledName*`, the existing replacement in
`shims/runtime/compat.c` is the place to extend if one of them is ever needed.

## 3. Classification and recommended source

`classify.py` demangles every symbol and attaches kind, domain, closure status and source
(`build/modern/swiftrt/classified.json`, lists in `build/modern/swiftrt/lists/`).

By kind: 60 Swift functions/accessors, 32 protocol method descriptors, 13 runtime C entry points,
11 protocol conformance descriptors, 7 metadata accessors, 7 nominal type descriptors, 6 force-load markers,
2 async function pointers, 2 associated type descriptors, 1 specialization, 1 each of protocol / base-conformance /
associated-conformance descriptor.

| domain (n) | proto | recommended | why |
| --- | ---: | --- | --- |
| RangeSet / DiscontiguousSlice (42, libswiftCore) | 42 | **B** | Apple's three files compile unmodified apart from one line (`enumerated().reversed()` -> `Array(...)`, to avoid `EnumeratedSequence: BidirectionalCollection`, 6.2) plus a 40-line shim of four stdlib-internal helpers. All 42 names match; `Mn` sizes equal Apple's (60 bytes). A is the fallback (closures 1-17 functions). |
| Int128/UInt128 Codable requirements (40) | 20 | **C** impls, **N** descriptors | 20 default implementations as trap stubs (iOS 16 has no `Int128`, nothing can call them; they exist so dyld binds the conformance descriptors). 20 `...Tq` method descriptors cannot be defined outside the iOS 16 protocol descriptors -> weak NULL. |
| Executor / SerialExecutor / Job requirements (14) | 7 | **B** + **N** | 4 default impls + 3 job-conversion inits by B (the inits are a bare `ret` in Apple's build, 4 bytes); the 7 new requirement descriptors weak NULL. |
| TaskExecutor API (9) | 3 | **B**, **B\*** | `UnownedTaskExecutor.Mn` and `withTaskExecutorPreference` (+ async pointer) proven; the protocol itself (`$sSchMp`, `$sSchScFTb`, 4x`Tq`) needs a declaring module literally named `_Concurrency` (the `Sc*` substitution table is keyed on the module name), or an A data harvest. Not proven (6 symbols). |
| Observations / ObservationTracking.changed (9) | 9 | **B** | Apple's whole Observation module compiles (474 exports, all 9 names). It would replace `shims/observation`; layouts of `ObservationTracking`/`_AccessList` must then agree everywhere (see §8). |
| layout-string value witnesses `swift_cvw_*` (7, AttributeGraph only) | 7 | **B** | `BytecodeLayouts.cpp` of 6.4.2 compiles unmodified outside the stdlib build (6 of 7 symbols); the 7th is a 4-line forward in 6.4.2 (`swift_allocateGenericValueMetadata`). |
| InlineArray / Builtin.FixedArray (3) | 3 | **B + C** | declaration-only `InlineArray` gives `Mn`/`Ma` (88 bytes, equal to Apple's); `swift_getFixedArrayTypeMetadata` hand-ported (≈110 lines C) and checked against macOS 27's own runtime (§6.3). A rejected: closure is 197 functions / 91 KB incl. typed `malloc`. |
| task/executor runtime entry points (5) | 3 | **C** | `isCancelledWithFlags`, `isCurrentExecutorWithFlags`, `job_run_on_task_executor` forward to the iOS 16 entry points. `swift_task_immediate` (32-fn closure) and `swift_task_deinitOnExecutor` (48-fn) are hand design (§7). |
| typed-throws AsyncSequence (4) | 0 | **N** | `Failure` assoc-type / `next(isolation:)` descriptors weak NULL; `shims/mobile/AsyncIteratorNext.swift` + `AssociatedWitness.c` already provide semantics. |
| force-load markers (6), `_diagnoseUnavailableCodeReached` (1) | 7 | **C** | one zero word each / one `fatalError` trampoline. |
| Darwin split (2) | 0 | **R** | `stdout.getter` and `POSIXErrorCode.init(rawValue:)` already exist in iOS 16 `libswiftDarwin`: rewriter provider remap only. |
| ContiguousArray prespecialization `Ts5` (1) | 0 | **A** | 6 functions / 680 bytes, pure code except the prespecialized `_ContiguousArrayStorage<AnyObject>` metadata (same situation as the existing `array_fix.o`). |
| Spatial `SPSize3D: AdditiveArithmetic` (1) | 0 | **B** | one retroactive conformance compiled with `-module-name Spatial`. |

By recommended source: B 59, C 32, N 31, B/N 10, B\* 6, B+C 3, R 2, A 1 = 144. Machine-readable:
`lists/weak-null.txt` (31), `lists/provider-remap.txt` (2), `lists/provided-by-prototype.txt` (101),
`lists/todo-unprototyped.txt` (the 10).

## 4. Where a correct implementation can come from

### (A) Apple's own iOS 27 code

`closure.py` disassembles the extracted iOS 27 images (`ipsw dyld extract`, local symbols are kept), builds the
function table, and follows direct `bl/b` edges plus `adrp+add/ldr` data references. 79 of the 144 symbols are
code; the other 65 are data (descriptors, method descriptors, async pointers).

* **22 roots (24 functions) are pure code** (no data reference, ≤40 functions, every out-of-image callee named
  and present on iOS 16): lifted to plain arm64 by `harvest.py` (disassemble -> rewrite -> assemble). Result:
  `PAC instructions left: none`, `undefined not on iOS 16: none` (Core 14/14, Concurrency 7/7, Observation
  1/1; Observation's one closure calls `swift_retain_x1/x9`, register-specialised entry points iOS 16 does not
  export: a 3-instruction shim each).
* 55 code roots reference data (metadata caches, descriptors, anonymous constants): they need a
  relocation-aware data harvest (relative pointers into `__swift5_*`, `__const`) that this work did not build.
  10 roots have closures of more than 20 functions (`swift_getFixedArrayTypeMetadata` 197 fns/91 KB,
  `swift_cvw_*` 25-37 fns/≈12 KB each, `swift_task_immediate` 32, `swift_task_deinitOnExecutor` 48,
  `swift_job_run_on_task_executor` 30, `swift_task_isCurrentExecutorWithFlags` 22).
* The arm64e -> arm64 rewrite is purely mechanical and size-preserving. Instructions found in the closures:
  `retab`, `blraa/blraaz`, `braa/braaz`, `autda/autdb/autia`, `pacda/pacdb/pacia/paciza`, `xpacd/xpaci`.
  `retab -> ret`, `blraa Xn,Xm -> blr Xn`, `braa(z) -> br`, every `aut*/pac*/xpac*` -> `nop` (pointers are unsigned on
  iOS 16, and the `mov x17,x16; xpacd; cmp; b.eq; brk #0xc472` check that follows an `autda` then compares equal).
  `pacibsp/autibsp` are hint-space NOPs on the A11 and stay. Out-of-image callees are stub islands into the
  cache; `resolve_islands.py` names them (105 distinct names; 14 are not on iOS 16: typed `malloc_type_*`,
  `dispatch_thread_*override*`, `swift_retain_preservemost`, `getResilientMetadataBounds`, C++ typed `operator new`);
  the typed `malloc_type_malloc` alone is reached by 12 closures (local copies of the array allocator, e.g.
  `RangeSet.union`), the rest only by the runtime-internal closures. Each is a one-line shim
  (`malloc_type_malloc(n, _) -> malloc(n)`), but it shows that harvested *allocating* code is not free of iOS 27-only
  libSystem dependencies, while the pure-code roots above are.
* Verdict: A is a good *second* source for pure leaf code and for prespecializations, and a good oracle; it is
  not a good first choice because (i) data needs a harvester, (ii) closures of the runtime entry points sit on
  6.x-private structures (task/job/executor layout, metadata caches), (iii) generic code copied from the
  cache carries no source-level intent to review.

### (B) Open-source Swift compiled for iOS 16

* Release: `swift-6.4.2-RELEASE` (sparse clone, ≈30 MB, `fetch_sources.sh`; `git ls-remote` shows 6.4.0-6.4.4).
* **Outside the stdlib build, as an ordinary module, with exact Apple names**: `-module-abi-name Swift`.
  This makes the compiler mangle the module as `s` (Swift) and is how Apple builds `_Concurrency` (extension
  members are `...sE...`, e.g. `$sScfsE13checkIsolatedyyF`; verified identical). Apple itself back-deploys the Span
  family this way (`libswiftCompatibilitySpan.dylib`). Flags: `-target arm64-apple-macosx27.0 -target-cpu apple-a11
  -parse-as-library -enable-library-evolution -enable-builtin-module -enable-experimental-feature AddressableTypes
  -define-availability 'SwiftStdlib 6.0:macOS 13.0, iOS 16.0'`, then `apple_platform.target_platform(..., device=True)`
  as `build_local_compat.py` does (platform iOS, minos 16.0, ad-hoc sign).
* What compiles cleanly: RangeSet, RangeSetRanges, DiscontiguousSlice (three files, two trivial workarounds);
  `import Builtin` declarations (InlineArray); the whole Observation module; `BytecodeLayouts.cpp`;
  `Executor.swift`-style extension members. What does not: anything using `Sc*` standard-substitution names for
  *new* types (needs a module named `_Concurrency`), and bodies that need runtime functions iOS 16 lacks.
* Residual imports of the B objects (all other 425 imports resolve on iOS 16 or in EncoreApps16): 4 from the
  Observation module (`Actor.assertIsolated`, `AsyncIteratorProtocol.next()` typed-Failure default + async pointer,
  `_stdlib_isOSVersionAtLeastOrVariantVersionAtLeast`) and 3 already provided by EncoreApps16
  (`swift_coroFrameAlloc`, `swift_getTypeByMangledNameInContext2`, `...InMetadataState2`).

### (C) Hand-written (shims style)

`proto/runtime.c`, `proto/Int128Containers.swift`, `proto/Misc.swift`, markers. Used where there is nothing
to compile (runtime C ABI), where the real behaviour cannot exist on iOS 16 (Int128), or where degradation is the
design (task executor preference).

### Toolchain inventory (`/Library/Developer/CommandLineTools/usr/lib`)

| item | covers | usable here |
| --- | --- | --- |
| `swift/macosx/libswiftCompatibility50.a`, `51`, `56`, `Concurrency`, `DynamicReplacements`, `Packs` (arm64+arm64e fat; same set for xros) | link-time hooks for 5.0-5.6-era runtimes: `swift50override_conformsToProtocol`, `class_getSuperclass` override, 5.6 task/voucher overrides, `swift_getFunctionTypeMetadataGlobalActorBackDeploy`, `swift_allocateMetadataPack`/`swift_allocateWitnessTablePack` | They target old OSes, nothing in them is 6.x. Packs/Concurrency could be relevant if a ported image uses variadic generics or global-actor function types on iOS 16 (not in the 144, so not needed now). |
| `swift-6.2/macosx/libswiftCompatibilitySpan.dylib` (+xros), install name `/usr/lib/swift/libswiftCompatibilitySpan.dylib`, built minos 11.0 (macOS) / 14.0 (Catalyst) | 35 exports: `Span`, `RawSpan`, `MutableSpan`, `MutableRawSpan`, `OutputSpan`, `OutputRawSpan` descriptors/accessors + `_count`/`_pointer` accessors, `Optional._unsafelyUnwrappedUnchecked` property descriptor; module `Swift` ABI names | Not in the 144; the template for B and a ready source if a future image imports Span (platform patch + sign). Needs checking against iOS 16 libswiftCore for its own imports. |
| `swift-5.0/iphoneos`, `swift-5.5/iphoneos` dylibs | Swift 5.0/5.5 ABI-stability redistributables (libswiftCore 23 MB, 2023) | Wrong runtime; a process can have only one. Not usable. |
| no `libswift_Concurrency` back-deploy, no iphoneos SDK | | the macOS SDK + target patching (as `build_local_compat.py`) is the only route |

## 5. Pipeline recommended

1. `collect_missing.py` + `scan_apps.py` -> exact set (re-run whenever a new image is ported; output is a diff).
2. Build `libEncoreSwiftRT` objects with `proto/build_proto.py` (B + C parts) and `harvest.py` (A leaf code)
   and fold them into `EncoreApps16.dylib` (§6.4). Exports must equal `lists/provided-by-prototype.txt`.
3. Rewriter/relinker: bind `lists/weak-null.txt` weak (NULL), apply `lists/provider-remap.txt`, redirect every other
   missing name to the EncoreApps16 ordinal (existing mechanism, names are exact).
4. Hand-design the remaining C items (§7) and the `_Concurrency`-named stub module for the TaskExecutor protocol.
5. Device tests in this order: Observation/Synchronization (already working), RangeSet users, InlineArray
   users, AttributeGraph (cvw), gestures (executors), task executor preference.

## 6. Prototype

### 6.1 Contents

`scripts/modern/swiftrt/proto/` -> `build/modern/swiftrt/proto/libEncoreSwiftRT.dylib`
(arm64, `LC_BUILD_VERSION` platform IOS minos 16.0, ad-hoc signed, deps libswiftCore, libswift_Concurrency,
libc++, libSystem, libobjc; exports limited to the missing names with `-exported_symbols_list`).

* `StdlibInternals.swift` + Apple's `RangeSet.swift`, `RangeSetRanges.swift`, `DiscontiguousSlice.swift` (B)
* `InlineArrayDecl.swift`, `TaskExecutorDecl.swift` (B, declaration only)
* `ConcurrencyBackport.swift`: SerialExecutor default members, job conversion inits (identity functions with
  Apple's names), `withTaskExecutorPreference` (degraded)
* `Int128Containers.swift` (C trap stubs), `Misc.swift`
* Apple's Observation module, `observation_tls.c` (pthread-key version of `ThreadLocal.cpp`) (B)
* `runtime.c`: `swift_getFixedArrayTypeMetadata` (port of `FixedArrayCacheEntry`), `swift_task_isCancelledWithFlags`,
  `swift_task_isCurrentExecutorWithFlags`, `swift_job_run_on_task_executor` (C)
* `cvw.cpp` + 6.4.2 `BytecodeLayouts.cpp` unmodified (B)
* force-load markers (C)

### 6.2 Proof

`verify_proto.py`:

```
exports: 101 | matches missing set exactly: 101 | extra exports: 0
per provider: libswiftCore 73, libswift_Concurrency 13, libswiftObservation 9, six force-load markers
still missing (not in prototype): 43   (31 weak-NULL N, 2 remap R, 10 below)
undefined imports resolved by iOS 16 /usr/lib/swift libs: 425; weak-null class: 4; not on iOS 16: 4 (Observation, see §4B)
platform IOS minos 16.0
```

`nm-proof.txt` lists every exported name with provider and demangled form. Unprototyped (10): `ContiguousArray...Ts5` (A),
`swift_task_immediate`, `swift_task_deinitOnExecutor` (C hard), `SPSize3D: AdditiveArithmetic` (B),
and the six `TaskExecutor` protocol symbols (B\*).

### 6.3 Checks that do run on the host

`proto/tests/run_host_tests.sh` links the *unmodified* `runtime.c` into a macOS test and compares
`swift_getFixedArrayTypeMetadata` with libswiftCore 27's own: for Int, String, Double, Int8, Bool x counts 1/3/5 the
metadata kind (`0x308`), size, stride, flags and extra inhabitants are identical (only `String x1` differs: the real
runtime returns the element metadata itself because String is addressable-for-dependencies; ours builds a
wrapper of identical layout) and copy/destroy witnesses run. PASS. Descriptor sizes of `RangeSet`,
`RangeSet.Ranges`, `DiscontiguousSlice(.Index)` (60) and `InlineArray` (88) equal Apple's.
No code in the dylib has been executed on iOS 16.

### 6.4 Integration (not applied; `scripts/build_mobile.py` and the shims are untouched)

1. In `scripts/build_local_compat.py::compile_all`, after `objects.extend(...)`, import
   `scripts/modern/swiftrt/proto/build_proto.py` and call a variant of `build()` that returns
   `[swift.o, observation.o, observation_tls.o, runtime.o, bytecode_layouts.o, cvw.o, markers.o]` (plus
   `harvest/libswiftCore.o`), run `target_platform(obj)` on each, append to `objects`; drop `observation/`
   objects and the `shims/observation` sources if Apple's Observation module replaces them.
2. Add `-Wl,-unexported_symbols_list,build/modern/swiftrt/proto/private-symbols.txt` (279 helper symbols such as
   `Collection._partitioningIndex`) to the final link; EncoreApps16 otherwise exports everything.
3. `build_mobile.py` needs no logic change: it already requires/validates exports from `aliases.txt`; add a
   `required.update(open('.../lists/provided-by-prototype.txt'))` so a regression fails the build, and the
   four residual Observation imports (`Actor.assertIsolated`, typed `next()`, `_stdlib_isOSVersionAtLeastOrVariant...`)
   as small shims in `shims/mobile`.
4. `rewrite_app.py`: nothing for B/C/A names (the existing "redirect imports that EncoreApps16 exports" rule).
   For `lists/weak-null.txt` use the existing weak-link path ("weak-links unresolved Swift protocol requirement
   descriptors"); for `lists/provider-remap.txt` change the import's library ordinal to `libswiftDarwin`.

## 7. Items needing a hand design

* `swift_task_immediate(task, executor)` (6.4: runs a task *without enqueueing* it on the caller's executor): the
  Swift side creates the task through `swift_task_create` with `Task_IsImmediateTask` (bit 16) set; iOS 16's flag
  set ends at bit 13 (5.8 header), so it has no immediate mode and would enqueue the task as usual; running it
  inline in `swift_task_immediate` as well would run it twice. Safe degradation: interpose `swift_task_create` (via `forced.txt`, as `swift_task_isCurrentExecutor`)
  to clear bit 16 and make `swift_task_immediate` a no-op (semantics: "starts soon", not "starts now").
* `swift_task_deinitOnExecutor(object, work, executorRef, flags)` (isolated `deinit`, SE-0371): run `work(object)`
  directly if `swift_task_isCurrentExecutor(executor)`, otherwise enqueue a heap job on the executor
  (`swift_task_enqueue`) whose run function calls `work`; for the main actor `dispatch_async(main)` is
  equivalent. **Implemented** in `proto/runtime.c`, see §10.3.
* `withTaskExecutorPreference`: done as "no preference"; `TaskExecutor` conformers in the family
  (`GestureTaskExecutor`) then never receive work from the runtime, tasks that would have run there run on the
  global executor.

## 8. Risks: Swift 5.8-era runtime vs Swift 6.4 code

1. **Protocol requirement growth (highest).** 31 requirement descriptors (`Tq/Tl/Tn`) of `Executor`,
   `SerialExecutor`, `AsyncIteratorProtocol`, `AsyncSequence` and the Codable container protocols live inside the iOS
   16 protocol descriptors, which lack them. Conformances compiled against 27 (`GestureExecutor`,
   `GestureTaskExecutor`, `__DictionaryDecoder`, …) carry resilient witnesses for them. The iOS 16 runtime skips a witness
   whose requirement pointer is NULL ("requirement introduced in a later version", present in 5.8 and 6.4.2
   `initializeResilientWitnessTable`) and **`fatalError`s** on a non-NULL pointer outside the protocol's requirement
   array (both versions). Hence: bind weak/NULL, never export fake data symbols. Any *caller* that dispatches through
   a NULL descriptor (witness offset = Tq - base) misbehaves; the runtime does not call the new requirements, and the
   family's own call sites for them are in code paths the iOS 16 runtime never takes, but this must be reviewed per
   protocol. Checked: `GestureExecutor` has local witnesses for the legacy `Executor.enqueue(UnownedJob)` and the
   new ones (the inlinable default implementations are re-emitted in the client), so iOS 16's runtime finds the
   requirement it uses.
2. **Metadata and descriptor format.** 6.x adds generic value parameters (`InlineArray`), the FixedArray metadata kind
   (`0x308`, runtime-private), value witness flag bits `IsNonCopyable 0x800000`, `IsNonBitwiseBorrowable
   0x1000000`, `IsAddressableForDependencies 0x2000000`, layout-string value witnesses (AttributeGraph's generic
   metadata point their witnesses at `swift_cvw_*`, whose layout strings are installed by
   `swift_cvw_instantiateLayoutString`), conformance flag bit 19 `HasGlobalActorIsolation` with a trailing
   `GlobalActorReference` (it is the *last* trailing object in 6.4.2, so an older reader that ignores it still finds
   the resilient witnesses and generic witness table). Unverified on a device: whether iOS 16's metadata instantiation
   accepts every pattern flag the 6.x compiler sets; the C++ `swift_cvw_*` implementation is the real one, but it was
   only compiled, not run.
3. **Isolated conformances (SE-0470).** iOS 16's `swift_conformsToProtocol` ignores isolation; casts that 6.2 would
   reject (isolated conformance used from a nonisolated context) succeed. `swift_conformsToProtocol2` is already a
   stand-in in `compat.c`; the dyld conformance map (`_dyld_find_protocol_conformance`) is irrelevant for dylibs
   outside the cache (they are scanned through `__swift5_proto`).
4. **Task, job and executor layouts.** `TaskCreateFlags` is bits 0-13 in 5.8 and gains 14 (discarding),
   15 (function consumed) and 16 (immediate) by 6.4.2 (bits 0-13 keep their meaning, checked against both headers),
   new `TaskOptionRecord` kinds exist, `SerialExecutorRef.implementation`
   gained a complex-equality bit (cleared in the forward), `Job`/`AsyncTask` sizes differ. All of this is behind
   runtime *calls*, which stay iOS 16; the A closures that touch them directly were rejected for that reason.
   Task creation already works in the rewritten apps, which is evidence for the flags in use.
5. **Runtime type lookup.** New mangling forms (integer generic arguments of `InlineArray<3, Int>`, typed throws `YK`,
   `Yi` isolation, `~Copyable` inverse requirements, `sending`) must be understood by whatever resolves
   `swift_getTypeByMangledName*` (iOS 16's demangler, or the compat.c replacement). Unknown nodes fail the lookup
   (nil metadata) and crash later.
6. **Compiler/stdlib skew.** Host compiler is 6.4.0, sources are 6.4.2, Apple's binary is an internal 6.4.2.1.9
   fork; B output was cross-checked by descriptor size only. Coroutine accessors compiled for the 27 target use
   `swift_coroFrameAlloc` (provided by EncoreApps16). Add `swift-demangle`/size comparisons of every `Mn` to the
   build as a gate.
7. **Observation replacement** changes the layout of `ObservationTracking` and `_AccessList` that the current shim
   defines itself; both sides (apps rewritten against the old shim, SwiftUI against Apple's) must agree. Safer: keep
   the shim and port only `Observations`/`changed` onto it.
8. **Heavy A closures** pull iOS-27-only libSystem functions (typed `malloc_type_*`, `dispatch_thread_*override*`,
   `os_unfair_recursive_lock_*`, `__dyld_*` hooks), so harvesting runtime internals wholesale is unsafe.
9. **Security/ABI hygiene.** Everything the objects export beyond the missing set must stay hidden
   (`private-symbols.txt`), otherwise EncoreApps16 would shadow stdlib internals such as
   `$sSlsE18_partitioningIndex...`.

## 9. Files

* `scripts/modern/swiftrt/`: `collect_missing.py`, `scan_apps.py`, `app_summary.py`, `closure.py`,
  `resolve_islands.py`, `hidden_types.py`, `harvest.py`, `classify.py`, `verify_proto.py`, `fetch_sources.sh`,
  `run_all.sh`, `proto/` (build, sources, `tests/`)
* `build/modern/swiftrt/`: `missing.json`, `app-imports.json`, `app-missing.json`, `closure-*.json`,
  `islands.json`, `hidden-types.json`, `classified.json`, `lists/`, `harvest/`, `proto/` (dylib, `nm-proof.txt`,
  `verify.json`, `private-symbols.txt`), `ios27/` (extracted Apple images), `swift-6.4.2/` (sparse sources, 30 MB)

## 10. Additions for the relinked iOS 27 images (EncoreModern16)

`scripts/modern/compat_gaps.py build/modern/out/encore27` lists imports of the relinked images that bind to
`EncoreModern16.dylib` but are not exported by it (they bind weak and are NULL at run time). The Swift-runtime rows
are now provided by the objects of `proto/` (all folded into `EncoreModern16.dylib` through the existing `rt` list in
`scripts/build_modern_compat.py`; no new object). `build_proto.py` exports them through `EXTRA_EXPORTS` and the
`is_utf8span_public` filter, because `missing.json` only covers SwiftUI/SwiftUICore/AttributeGraph and the apps
(`verify_proto.py` therefore reports a non-zero "extra exports" count; that is expected).

### 10.1 Layout-string metadata initialization (`proto/cvw.cpp`)

* `swift_cvw_initStructMetadataWithLayoutString` and `swift_cvw_initEnumMetadataMultiPayloadWithLayoutString` are
  ports of `swift_cvw_initStructMetadataWithLayoutStringImpl` (Metadata.cpp) and
  `swift_cvw_initEnumMetadataMultiPayloadWithLayoutStringImpl` (Enum.cpp) of swift-6.4.2, together with the helpers they
  need and iOS 16 does not export: `_swift_refCountBytesForMetatype`, `_swift_addRefCountStringForMetatype`,
  `installCommonValueWitnesses`, `performBasicLayout`, `getMutableVWTableForInit` (struct and enum). The bodies are
  Apple's; the type layout, VWT publication (`publishLayout`) and layout string (stored in the metadata's layout-string
  slot, consumed by the `swift_cvw_*` witnesses of `bytecode_layouts.o`) are therefore the ones the 6.x compiler expects.
* Differences: layout strings and copied VWTs come from `posix_memalign` instead of `MetadataAllocator` (never freed,
  same lifetime as metadata; only the allocation tag differs); the pod/value-buffer helpers
  (`_swift_pod_copy`, ...) are local copies, the builtin integer VWTs (`$sBi8_WV` ...) bind to iOS 16 libswiftCore; asserts
  are compiled out (`-DNDEBUG`, as in Apple's release runtime).
* Not run on a device. The remaining `swift_cvw_init*` entry points (single case, single payload) are not imported by
  anything relinked so far.

### 10.2 Swift 6.2 stdlib: UTF8Span, OutputSpan, String/Unicode members

`proto/UTF8SpanDecl.swift`, `UTF8SpanHelpers.swift`, `UTF8SpanStdlib.swift` plus Apple's `UTF8SpanIterators.swift` and
`UTF8SpanFundamentals.swift` (compiled unmodified from the 6.4.2 tree), built into `swift.o` with `-module-abi-name Swift`
and `-enable-experimental-feature LifetimeDependence`. Result: the exact names (`$ss8UTF8SpanV...`, `...V17CharacterIteratorV...`,
`...V21UnicodeScalarIteratorV...`) and the real ABI: `UTF8Span` is a frozen `{UnsafeRawPointer?, UInt64}` (count in
bits 55:0, ASCII bit 63, NFC bit 62), BitwiseCopyable, `~Escapable`.

* Exported: the whole public surface of `UTF8Span` and its two iterators (`init(unchecked:isKnownASCII:)`, `span`,
  `makeCharacterIterator`, `makeUnicodeScalarIterator`, `next`/`previous`/`skipForward`/`skipBack`/`reset*`/`prefix`/`suffix`/
  `currentCodeUnitOffset`, metadata accessors/descriptors), `OutputSpan`'s descriptor and accessor
  (`$ss10OutputSpanVMa/Mn`, declaration only: stored `{pointer, capacity, count}` and `deinit` are Apple's, like
  `InlineArrayDecl.swift`).
* `String.init(copying: UTF8Span)`, `String._validate(_:as:)` and `Unicode._CharacterRecognizer.==` live on types owned by
  iOS 16's libswiftCore, so they are free functions bound to Apple's mangled names with `@_silgen_name` (an `extension`
  here would mangle with an `E` marker). `copying:` decodes with `String(decoding:)` (validates, same result for valid input);
  `_validate` is Apple's generic transcoding loop for every encoding (no UTF-8/ASCII fast path); `==` compares the byte
  representation of the two recognizers, because the 5.8 layout (loaded) and the 6.x layout (caller) of the private state
  differ and the type has no padding.
* **Approximation: grapheme breaking.** iOS 16 does not export the Unicode property tables Apple's iterator uses.
  `CharacterIterator` therefore drives the public `Unicode._CharacterRecognizer` of iOS 16 (the machine `String` uses on the
  device): forward = Apple's algorithm; backward = nearest context-free break (`quickBreak`) at or before the position, then the
  forward machine up to it, instead of Apple's pairwise look-back. Boundaries equal the device's own `Character` boundaries
  (Unicode 14 rules on iOS 16.7: no GB9c Indic conjunct rule). A host test (macOS 27 runtime, forward/backward over
  flags, ZWJ families, CRLF, Hangul, Devanagari) matched `String` exactly.
* Not provided (nothing relinked imports them): `UTF8Span.init(validating:)`, `checkForASCII/NFC`, comparisons,
  `String.utf8Span`, the rest of the Span family (`OutputSpan` members are all `@_alwaysEmitIntoClient`).
* `Span`'s `_pointer`/`_count` are `@usableFromInline internal`, so the port reads them via `Span.withUnsafeBufferPointer`
  and rebuilds a Span with `Span(_unsafeStart:count:)` (same representation).

### 10.3 `swift_task_deinitOnExecutor` (`proto/runtime.c`)

Port of `swift_task_deinitOnExecutorImpl` (Actor.cpp) onto iOS 16 exports: if `swift_task_isCurrentExecutor(executor)`
(complex-equality bit cleared) run `work(object)` inline; otherwise allocate a 64-byte `Job` (immortal HeapObject
header, kind 196 = `IsolatedDeinit`, priority of the current task or thread) and `swift_task_enqueue` it; its run function
frees the job and calls `work(object)`. Approximations: no default-actor `tryLock` fast path for an actor deinitializing on
itself (it is enqueued on itself, which is still a correct hop), no `TaskLocal::StopLookupScope` (the deinit can see the
caller's task-locals), no voucher capture, the job kind is unknown to the 5.8 runtime and treated like any non-task job.

### 10.4 Status

`compat_gaps.py` rows for `_$ss*`, `_$sS*` (Swift module) and `_swift_*` on `EncoreModern16.dylib`: 19 before (the 18 above
plus `swift_cvw_allocateGenericValueMetadataWithLayoutString`, which was only missing from a stale build), 0 after.
Verified on a build of the compat dylib made without `shims/modern/swift/UIKit`, which did not compile at the time (files
under active edit). Nothing was run on a device.

## 11. Variadic and value generics, layout-string metadata (scripts/modern/swiftrt/proto/packs.cpp)

Found on the device (SwiftUI 27 `SceneBridge` stores a `Predicate<String>?`; `Foundation.Predicate` is
`struct Predicate<each Input>`):

* iOS 16's runtime has no pack support in generic metadata. Its cache key covers one word per generic
  *parameter*, but pack and value generics pass extra key arguments (pack shapes, values), so instantiations
  collide; on-stack packs are stored without uniquing; and `checkTransitiveCompleteness` reads every key argument as
  metadata (a shape count of 1 faults at address 0x1).
* Fix: `swift_getGenericMetadata` is inline-hooked (ellekit `MSHookFunction`). Descriptors whose generic
  context has `HasTypePacks` (0x1) or `HasValues` (0x4) are instantiated by packs.cpp: packs uniqued
  (`swift_allocateMetadataPack` semantics), the type's instantiation and completion functions run, and the
  metadata is marked *canonical statically-specialized* (class flags, or value-type trailing flags: the
  pattern's `HasTrailingFlags` bit is set copy-on-write and the metadata is moved into an allocation with room
  for the flags word). iOS 16's `performOnMetadataCache` treats such metadata as complete without walking its
  arguments, so state checks and transitive-completeness walks of enclosing types (e.g.
  `Optional<Predicate<String>>`) never see pack or value arguments.
* The exported `swift_getGenericMetadata` on iOS 16 is a single `b _swift_getGenericMetadata`. Hooking it
  directly makes ellekit fall back to a `brk #1` hook, which kills an app process (SIGILL, ESR 0xf2000001);
  the hook follows the tail branch and patches the implementation (which also covers libswiftCore's internal
  callers).
* `swift_cvw_allocateGenericValueMetadataWithLayoutString` must allocate the 5.9+ metadata header (layout
  string + value witnesses). Forwarding to iOS 16's `swift_allocateGenericValueMetadata` (VWT-only header)
  made `setLayoutString` write the word *before* the allocation. packs.cpp now allocates with the 6.4.2 header.
* `swift_initRawStructMetadata` / `swift_initRawStructMetadata2` (`@_rawLayout`: `Mutex`, `Atomic`) are in
  shims/modern/runtime/RawLayout.c.

Limits: iOS 16's demangler cannot build pack types from mangled names (`swift_getTypeByMangledName` returns
NULL for them), and type-name printing of such metadata walks the arguments as metadata.
