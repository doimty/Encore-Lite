# Foundation Swift seam for the iOS 27 SwiftUI family

Status: 20 December 2026.  Provides **all 179** Foundation symbols of `build/modern/stage/missing.json` (key `Foundation`) from
`/usr/lib/EncoreModern16.dylib`.  Nothing here touches the phone; it is validated by compiling, by `nm`, by the undefined-symbol
audit and by a native host test of the logic (section 6).

## 1. What is missing and why it can be provided

iOS 27's SwiftUI/SwiftUICore import Swift API of Foundation that iOS 16's Foundation lacks.  Foundation must stay iOS 16
system-wide, so the missing pieces are compiled into EncoreModern16.  The 179 names fall into:

| cluster | symbols | what it is |
| --- | ---: | --- |
| Date styles and `DiscreteFormatStyle` | 85 | iOS 18 protocol (`discreteInput(before:/after:)`, 12 names) and its conformances; `Date.FormatStyle.Attributed`, `Date.VerbatimFormatStyle.Attributed`, `Symbol.*.omitted`, `ComponentsFormatStyle.isPositive`/discrete (53); `Date.AnchoredRelativeFormatStyle` (20) |
| `Duration` style additions | 15 | dynamic-member lookup into the plain style, `TimeFormatStyle.grouping`, discrete conformances of the Time/Units styles and their `Attributed` variants |
| `#Predicate` runtime | 25 | `Predicate<each Input>`, `PredicateExpressions.Value/Variable/Disjunction/PredicateEvaluate/StringLocalizedStandardContains`, `build_*`, Codable conformances, `NSPredicate(Predicate)`, `NSSortDescriptor(SortDescriptor)` |
| `AttributedString` iOS 26 additions | 40 | `UTF8View`/`UTF16View` (+ the `AttributedStringProtocol.utf8/utf16` dispatch thunks), `isValid(within:)`, `transform(updating:)`, `DiscontiguousAttributedSubstring`, `WritingDirection`(+Attribute), `AttributeContainer.filter`, `AttributeScope.attributeKeys`, `Runs[nsAttributedStringKeys:]`, `String(_characters:)`, `CharacterView._count` |
| `ProgressManager` / `Subprogress` / `NSProgress.subprogress` | 7 | iOS 26 progress API |
| Coders with configuration | 4 | `JSONDecoder/JSONEncoder/PropertyListDecoder/PropertyListEncoder` dispatch thunks |
| misc | 3 | `String.data(using:allowLossyConversion:)` (YouTube needs it), `Date.>=`, `Date.<=` |

## 2. Technique

`shims/modern/swift/<Module>/*.swift` is normally compiled with `-module-name <Module>`.  That cannot work for Foundation: a module
called Foundation cannot import the SDK's Foundation (it would have to redefine `Date`, `Data`, `Locale`, ...).  The seam is therefore
compiled as module `EncoreFoundationSeam` with **`-module-abi-name Foundation`** (the technique of `docs/modern/swift-runtime.md`
for `Swift`), against the SDK's Foundation, with the same flags as the other modern Swift seams (`arm64-apple-ios16.0-macabi`,
`-enable-library-evolution`, `-target-cpu apple-a11`, then `target_platform`).  Consequences, all handled by
`scripts/modern/foundation/build_foundation_seam.py`:

* Everything declared at the top level of the seam (`DiscreteFormatStyle`, `Predicate`, `PredicateExpressions`, `ProgressManager`,
  `DiscontiguousAttributedSubstring`, ...) mangles exactly like Apple's (`$s10Foundation...`) and shadows the SDK's declaration.
* Types nested in an *existing* Foundation type (`Date.FormatStyle.Attributed`, `Date.AnchoredRelativeFormatStyle`,
  `AttributedString.UTF8View`, `AttributeScopes.FoundationAttributes.WritingDirectionAttribute`, `String...`) are mangled with an
  extension marker Apple's names lack (`...VAAE10AttributedV...`).  The script demangles both name sets, strips
  `(extension in Foundation):` and emits `.set <Apple name>, <seam name>` for every exact match (110 aliases;
  `make_aliases`, all pairs verified to demangle identically).
* The SDK already contains the iOS 18/26 declarations the seam re-implements, so references to the seam's nested types use the
  module selector (`Date.FormatStyle.EncoreFoundationSeam::Attributed`, `-enable-experimental-feature ModuleSelector`).
* New API that would have to be a vtable/witness slot of an iOS 16 type is emitted as the *thunk* the importer calls
  (`@_silgen_name("...Tj")`: `JSONDecoder.decode(_:from:configuration:)` and friends, `AttributedStringProtocol.utf8/utf16`); the
  thunk resolves the implementation from the concrete type instead of a witness table that iOS 16 conformers do not have.
* Sources compiled verbatim from **Apple's swift-foundation `swift-6.4.2-RELEASE`** (the iOS 27.2 era), fetched by the script into
  `build/modern/foundation/swift-foundation` (sparse, ~0.7 MB; `FOUNDATION_SRC=<checkout>` to reuse one) and patched mechanically in
  `scripts/modern/foundation/upstream.py` (`package` -> `internal`, private imports dropped, `Atomic` -> locked counter, a few
  iOS 16.4+/18 API calls rewritten): the `Predicate` directory without archiving/NSPredicate conversion (28 files, ~3,900 lines) plus
  `FoundationInternationalization/Predicate/LocalizedString.swift`, compiled with `-D FOUNDATION_FRAMEWORK` as Apple ships it.
  `DiscreteFormatStyle.swift` (protocol and default implementations) is Apple's, copied into
  `shims/modern/swift/Foundation/DiscreteFormatStyle.swift`.
* Hand-written ports of the Date/Duration code (`DateStyles.swift`, `DateRelativeStyles.swift`, `DurationStyles.swift`) keep
  Apple's algorithms (update-schedule reduction, `Calendar.bound`, `AnchoredRelativeFormatStyle.bound`, `Duration.bound`,
  rounding) and replace only what reads iOS 18 internals (see 4.).

Resilience: every new type is reached through its metadata accessor/descriptor, so layouts are the seam's own.  Layouts that
iOS 16 fixes (the stored properties of existing structs) cannot grow: that is why `ComponentsFormatStyle.isPositive` and
`Duration.TimeFormatStyle.grouping` are approximated (4.).

## 3. Build integration (for the lead)

`shims/modern/swift/Foundation/` must **not** go through the generic "Swift seam modules" loop of `scripts/build_modern_compat.py`
(it would compile it with `-module-name Foundation`, which fails).  Apply:

```python
# near the imports
sys.path.insert(0, str(ROOT / 'scripts/modern/foundation'))
import build_foundation_seam as foundation_seam

# in main(), replace the "Swift seam modules" loop header by:
        for mod in sorted(p for p in (SHIMS / 'modern' / 'swift').glob('*') if p.is_dir() and p.name != 'Foundation'):
            ...unchanged...
        # Foundation seam (module-abi-name Foundation + alias object), docs/modern/foundation-seam.md
        foundation_objects, foundation_report = foundation_seam.build(work / 'foundation',
                                                                       missing=ROOT / 'build/modern/stage/missing.json', sdk=sdk)
        objects += foundation_objects
        print('foundation seam: %(provided)d of %(wanted)d' % foundation_report)

# where private-symbols.txt is assembled (the `hide` list), append the seam's internal names:
        hidden = list(keep)                       # existing list of SWIFTRT names that stay hidden
        hidden += (work / 'foundation/foundation_private_symbols.txt').read_text().split()
        (work / 'private-symbols.txt').write_text('\n'.join(hidden) + '\n')
        hide = ['-Wl,-unexported_symbols_list,' + str(work / 'private-symbols.txt')]
```

(`hide` must be built even when `SWIFTRT/private-symbols.txt` is absent.)  Notes:

* `build()` writes `foundation_seam.o`, `foundation_aliases.o`, `foundation_private_symbols.txt` (every seam-internal name; hiding them
  leaves exactly the 179 names plus `_stdlib_isVariantOSVersionAtLeast` exported, checked by a test link), `foundation_provided.txt`
  and `foundation_report.json` into `work/foundation`.
* The alias object also carries two **weak** definitions: `String.data(using:allowLossyConversion:)` (already strong in
  `local/takeover/base/foundation_shim/fs.o`, which wins) and `_stdlib_isVariantOSVersionAtLeast` (Catalyst-built Swift objects ask
  for the variant OS version; `shims/subviews/Version.s` is not part of EncoreModern16, and Foundation's inlined `#available`
  would otherwise bind NULL).  If the lead's build adds its own forwarder, both coexist.
* Required order: after `observation.o`/the RangeSet objects are in `objects` (the seam references `Observation`, `RangeSet`,
  `DiscontiguousSlice`, `swift_coroFrameAlloc`, all provided there; `scripts/modern/foundation/check_undefined.py <obj>` audits).
* The seam's `-D FOUNDATION_FRAMEWORK` / `-define-availability` flags apply to its own compile only.
* Network: the first build fetches swift-foundation (`git clone --depth 1 --filter=blob:none --sparse`); set `FOUNDATION_SRC`
  to a checkout of tag `swift-6.4.2-RELEASE` to stay offline.  `FOUNDATION_GEN` redirects the generated sources.
* The relinker redirects an import only when the dylib exports the exact name, which the 179 names now are.

## 4. Fidelity: what is Apple's code and what is approximated

Faithful (Apple's source or algorithm, same results):
`DiscreteFormatStyle` (+ all default implementations), `Predicate` and all `PredicateExpressions` incl. `build_evaluate`,
`build_Disjunction`, `StringLocalizedStandardContains`, `Predicate(all:/any:)`; `Date.FormatStyle`/`Date.VerbatimFormatStyle`
`Attributed` + `attributedStyle` + discrete bounds (the update schedule is Apple's reduction, fed with the date fields found in
the attributed output instead of Apple's internal field collection); `Symbol.*.omitted`; the number/unit selection, rounding and
discrete bounds of `Date.AnchoredRelativeFormatStyle`; `Duration.UnitsFormatStyle` discrete bounds (Apple's `bound/interval`
maths on the public properties); `Duration.TimeFormatStyle` discrete bounds; the configuration coders; `WritingDirection`,
`WritingDirectionAttribute`; `String.data(using:)`, `String(_characters:)`, `Date.>=/<=`.

Approximated (each is a no-crash degradation; none changes a type's layout):

| item | approximation | effect |
| --- | --- | --- |
| `Date.ComponentsFormatStyle.isPositive` | iOS 18 added a stored property; iOS 16's struct has no room.  Getter returns `true` (the default), setter ignored | countdown timers get the "moving upper bound" schedule |
| `ComponentsFormatStyle` discrete bounds | smallest field shown (default seconds) decides the step; Apple's 650-line closed implementation not reproduced | updates at second/minute/hour/day boundaries of the interval |
| `Duration.TimeFormatStyle.grouping(_:)` | no stored slot on iOS 16: returns the style unchanged (automatic grouping) | only matters for >= 1000 hours |
| `AnchoredRelativeFormatStyle.format` | the (number, unit) pair is formatted with `NSRelativeDateTimeFormatter` (iOS 16's libicucore has no `ureldatefmt`); selection of number/unit is Apple's | same strings in common locales; unit style mapping wide/spellOut/abbreviated/narrow -> full/spellOut/short/abbreviated |
| `AttributedString.UTF8View/UTF16View` | iOS 16 `AttributedString.Index` only names unicode-scalar boundaries; indices inside a scalar round down to the scalar start, element iteration steps by scalar | counts, distances and `index(_:offsetBy:)` are exact on scalar boundaries; ASCII/BMP text is exact |
| `transform(updating:)` | ranges are tracked by comparing text before/after (common prefix/suffix) | exact for one contiguous edit |
| `DiscontiguousAttributedSubstring` | struct of `(base, RangeSet)`; `runs` is the run list of the concatenated text | run ranges are relative to the concatenation |
| `AttributeContainer.filter(...)`, `AttributeScope.attributeKeys` | scope keys are found by reflection over the scope structs (Foundation + loaded UIKit/SwiftUI/Accessibility scopes) instead of Apple's internal `Type.fields` | same key sets as long as reflection metadata is present |
| `Runs[nsAttributedStringKeys:]` | SPI return type `NSAttributesSlice` reproduced from the getter's disassembly: `(runs, [String])`, sequence of the runs | **unverified against the SwiftUI call site** |
| `NSPredicate(Predicate)` | block-based `NSPredicate` evaluating the Swift predicate (Apple converts to an NSExpression tree with private API) | filtering/`evaluate(with:)` match; SQLite-backed Core Data fetches cannot translate a block predicate |
| `Predicate: Codable` | conformances exist, coding throws (Apple's archiving needs `ReflectionInternal`) | predicates cannot be archived |
| `ProgressManager`/`Subprogress` | compact re-implementation: optional total, completed count, weighted child fractions, released children count as finished, Observation-visible; `NSProgress.subprogress` drives a child `Progress` | no `Properties`/`withProperties`, `ProgressReporter`, cancellation bridge |
| `Date/Verbatim FormatStyle` discrete bounds | schedule re-derived from a probe format on every call (no cache) | negligible cost, but not free |

## 5. Not provided / limits

* Nothing of the 179 is missing by name.  The `Runs[nsAttributedStringKeys:]` layout and the `ComponentsFormatStyle` semantics are the
  two items most worth checking on the phone first.
* `FoundationAttributes.writingDirection` (the property of the scope struct) cannot be added to an iOS 16 struct; keypath-based
  `attributes.writingDirection` therefore needs the key type (`WritingDirectionAttribute.self`) rather than the dynamic member.
* iOS 27 inlinable code calling `CharacterView._index/_distance` (iOS 17+ `#available` branches) is not provided; those branches are
  not taken on iOS 16.

## 6. Validation

```
FOUNDATION_SRC=<swift-foundation checkout> FOUNDATION_GEN=/tmp/fseam/gen \
  python3 scripts/modern/foundation/build_foundation_seam.py --out /tmp/fseam/out     # 179 of 179
python3 scripts/modern/foundation/check_undefined.py /tmp/fseam/out/foundation_seam.o  # 4 names: _count and _stdlib_isVariantOSVersionAtLeast are defined by the alias object (pass both .o files to audit),
                                                                                       # _index/_distance are only reached from iOS 17+ #available branches
python3 scripts/modern/foundation/host_test.py                                         # logic tests on the Mac
```

`host_test.py` compiles the seam natively (macOS SDK Foundation underneath, deployment target 13 so the SDK's own iOS 18/26 members
stay hidden as in the real build) with `scripts/modern/foundation/tests/main.swift` and runs it: date/time bounds are the next
second/minute and the output changes there, `omitted` removes exactly one field, the anchored style prints "in 5 hours" /
"tomorrow" / "in 2 minutes" and round-trips through Codable, duration bounds land on the half-unit rounding points, UTF-8/16
counts/offsets agree with `String`, `transform(updating:)` keeps tracked ranges on their text, progress trees add up, predicates
(equality, disjunction, composed `build_evaluate`, `localizedStandardContains`) evaluate, scope keys/filters/WritingDirection
behave, and the configuration coders round-trip.  It cannot test the iOS 16 ABI; that needs the phone.

## 7. Files

* `shims/modern/swift/Foundation/` -- `DiscreteFormatStyle`, `DateStyles`, `DateRelativeStyles`, `DurationStyles`,
  `AttributedStringViews`, `AttributedStringRuns`, `Coders`, `Strings`, `ProgressManager`, `NSInterop`, `PredicateSupport`.
* `scripts/modern/foundation/` -- `build_foundation_seam.py` (compile + alias generation + hide list), `upstream.py`
  (fetch/patch of swift-foundation sources), `check_undefined.py`, `host_test.py`, `tests/main.swift`.
