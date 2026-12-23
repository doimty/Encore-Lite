# UIKit seam for SwiftUI 27 on iOS 16

Scope: what the iOS 27 `SwiftUI`, `SwiftUICore` and `AttributeGraph` images need from UIKit (and, secondarily,
QuartzCore, CoreText, UIFoundation and Foundation) that an iOS 16.7 process does not provide, and how to supply it
from a layer loaded into the app on top of the iOS 16 UIKit. UIKitCore stays iOS 16.

Everything below was measured on the images in `/tmp/h27/x` (iOS 27.2 cache, arm64e) against the iOS 16 export tables
in `/private/tmp/ios16_tbds`, the iOS 16.7 cache (20H392) and UIKitCore 27 extracted from the iOS 27 cache. No phone
access was used. Data and scripts: `build/modern/uikitseam/` and `scripts/modern/uikitseam/` (see the last section).

## 1. Headline findings

1. **The gap is a Swift gap, not a selector gap.** SwiftUI 27 imports 1,009 symbols from UIKit; SwiftUICore and
   AttributeGraph import none. 633 are present on iOS 16, but 245 of those are exported only by
   `/usr/lib/swift/libswiftUIKit.dylib` (the iOS 16 Swift overlay), not by UIKit/UIKitCore. Counting the overlay as a
   provider, **376 symbols are missing everywhere on iOS 16** (not the 626 you get from UIKit/UIKitCore alone):
   320 Swift symbols, 31 ObjC classes (+1 metaclass), 24 C symbols (2 functions, `__UIUpdateAdaptiveRateNeeded` and
   `__UICurrentHitTestContext`, and 22 data constants). The existing compat library (`build/mobile/EncoreApps16.dylib`)
   already exports 26 of the 376 (trait types and accessors from `shims/trait-storage`, `UITraitBridgedEnvironmentKey`,
   `UIPopoverPresentationControllerSourceItem.frame(in:)`), so 350 remain.
2. **iOS 27 UIKitCore contains a Swift `UIKit` module that is coupled to SwiftUI.** `UIHostingViewBase` (the object
   that owns `ViewGraphHost`, drives layout/updates/safe area/keyboard/scene state for every `_UIHostingView`),
   `UICorePlatformViewHost` (the host for `UIViewRepresentable`), `UIPlatformHitTestingManagedView`,
   `UITextInputLayoutControllerBridge`, `UICoreViewControllerProvider` and the trait/environment bridge are Swift
   code inside UIKitCore 27 that takes `SwiftUI.*` types in its signatures (293 of the 5,193 Swift declarations that
   `swift-dump` finds in UIKitCore 27 mention `SwiftUI.`; the toolbar, floating bar and swipe-action types among them are UIKit-internal SwiftUI views that
   SwiftUI itself does not import). 125 of the 376 missing symbols belong to the hosting cluster alone, with 531
   symbol-to-function references from SwiftUI (every `_UIHostingView.init` specialization). This is the first thing to build.
3. **Selectors are a small problem.** `objc_selrefs` of SwiftUI+SwiftUICore holds 4,083 names, but most are method
   names SwiftUI itself defines. Only 405 distinct selectors are actually loaded in code (SwiftUI 372, SwiftUICore 42).
   Of those, 26 are high-confidence sends to a UIKit class whose iOS 16 implementation lacks them (section 4), and
   about 37 more are flagged only because a same-named method exists on some new 27 class (`frame`, `delegate`,
   `initWithCoder:` ... : benign). The generated `UIKitSelectorTable.inc` (public API headers) covers 2 of them.
4. **26 reverse hooks** (SwiftUI methods that override an iOS 27 UIKit hook which iOS 16 UIKit never calls):
   `_bridgedUpdateConfigurationUsingState:` on the three list cell classes, `_parentGestureRecognizerContainer` /
   `_childGestureRecognizerContainers` / `_hitTestWithContext:` on `HostingScrollView` containers, plus 10
   `AccessibilityNode` properties, 8 `DocumentViewController` overrides (new class), `UIKitTabBarController
   initWithTabs:`, `_highlightContainerLayer`. Hooks whose host method is also *sent* by SwiftUI (`_contentMarginsDidChange`,
   `_sceneRegionsDidChange`, `_safeAreaCornerInsetsDidChange`, `_shouldNotifyGeometryObservers`) appear in section 4.
5. **No dependency found** for: UIUpdateLink, UIKit observation tracking, UIGlassEffect, symbol effects, keyboard layout
   guide, drag and drop beyond one flag, pointer interactions beyond the Swift pointer types (already in the overlay).
   SwiftUI 27 reaches those through SwiftUICore/RenderBox/CoreMaterial/Symbols instead of UIKit imports.
6. **Secondary libraries** (imports from SwiftUI+SwiftUICore that are missing on iOS 16): QuartzCore 25 of 162,
   CoreText 47 of 184, UIFoundation 5 of 51 (one of them, `_UIFontTextStyleBody`, exists in UIKitCore: retarget
   only), Foundation 179 of 1,337 (all Swift: date format styles, `AttributedString` views, predicates, progress).

## 2. How this was measured

| Step | Script | Notes |
| --- | --- | --- |
| Missing imports | `01_missing_symbols.py <lib>` | `nm -m -u` on the iOS 27 images, minus the iOS 16 tbd export sets of the provider **and** its Swift overlay dylib; second column shows other iOS 16 libraries that do export it (retargeting only) |
| ObjC index | `02_build_objc_index.py` | `ipsw class-dump` of UIKitCore, UIFoundation, QuartzCore, Foundation, CoreFoundation, libobjc, CollectionViewCore on both caches; SwiftUI/SwiftUICore on 27 |
| Selector gaps | `03_selectors.py` | selref names (extracted images store offsets into the cache selector pool; resolved with `ipsw dyld objc --sel`); per selector: which 27 classes implement it, whether the iOS 16 superclass chain has it |
| Who uses what | `04_xrefs.py` | static ADRP/ADD/LDR scan of `__text` (cache images reference selectors, classes and exports by direct address, not via GOT); gives SwiftUI function names per symbol/selector |
| Reverse hooks | `05_hooks.py` | SwiftUI classes whose UIKit superclass chain implements a method on 27 but not on 16 |
| UIKit 27 internals | `06_summarize_funcs.py`, `07_closure.py` | API surface and direct-call closure of Swift functions inside UIKitCore 27 (feasibility of carving) |
| Clusters/tables | `08_cluster.py`, `09_export_tables.py` | rule-based clustering, TSV export |

Caveats: xrefs only see direct ADRP pairs (indirect users such as vtable or witness calls are invisible, so
"referenced by N functions" is a lower bound). The selector receiver is not known statically, hence the high/medium
confidence split. UIKitCore 27's external imports (stub islands) could not be symbolicated from the extracted image,
so the carve closure lists selectors and exported-symbol references, not every cross-image call.

## 3. Inventory per cluster

Counts are items missing on iOS 16. `sent` = selectors SwiftUI loads in code with a missing receiver implementation
(high confidence); `refs` = sum over the cluster's missing symbols of the SwiftUI/SwiftUICore functions referencing each
(a function that touches three symbols counts three times; a lower bound, see caveats).
`UIKit27 B` = bytes of the corresponding code in UIKitCore 27 (rough implementation size).

| Rank | Cluster | Swift | ObjC cls | C | Other-lib | sent sel | Hooks | refs | UIKit27 B | Seam size | Risk |
| ---: | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | :---: | :---: |
| 1 | hosting (+`__UIUpdateAdaptiveRateNeeded`) | 125 | 0 | 1 | 0 | 0 | 0 | 553 | 25,448 | L | high |
| 2 | CoreText: line/run API, `LineHeight`, `TextAlignment` | 0 | 0 | 0 | 39 | 0 | 0 | 207 | - | M | medium |
| 3 | traits (UITraitOverrides, UIMutableTraits, env bridge) | 40 | 0 | 1 | 0 | 1 | 0 | 89 | 2,736 | M | medium |
| 4 | scene (connection options, activation requests) | 32 | 5 | 1 | 0 | 1 | 0 | 21 | 1,892 | M | medium |
| 5 | scroll edge effects / pockets / scroll hooks | 8 | 4 | 0 | 0 | 2 | 0 | 5 | 496 | S | low |
| 6 | hit testing and gesture containers | 9 | 1 | 1 | 0 | 2 | 3 | 9 | 2,072 | M | medium |
| 7 | list / cell configuration | 14 | 0 | 0 | 0 | 2 | 3 | 25 | 1,040 | S-M | medium |
| 8 | menus (UIMenu/UIAction/UICommand/UIKeyCommand inits) | 4 | 0 | 3 | 0 | 1 | 0 | 32 | 2,228 | S | low |
| 9 | bar buttons, navigation, search | 19 | 2 | 3 | 0 | 3 | 0 | 22 | 1,824 | M | medium |
| 10 | text input bridge (TextField/TextEditor) | 38 | 0 | 0 | 0 | 9 | 0 | 62 | 3,192 | M | medium |
| 11 | CoreText adaptive glyph, UIFoundation text | 0 | 0 | 0 | 13 | 0 | 0 | 41 | - | S | low |
| 12 | attributed-string scopes (UIKitAttributes) | 7 | 0 | 0 | 0 | 0 | 0 | 3 | 252 | S | low |
| 13 | button configuration, slider ticks, symbols | 12 | 0 | 0 | 0 | 0 | 0 | 12 | 736 | M | medium |
| 14 | presentation (sheets, zoom transitions, split view) | 2 | 2 | 0 | 0 | 0 | 0 | 3 | 328 | S | low |
| 15 | Foundation Swift (date styles, AttributedString views, predicates) | 0 | 0 | 0 | 179 | 0 | 0 | - | - | L | medium |
| 16-28 | a11y 2C/10 hooks, text items 5, text formatting 16, tabs 4 classes, documents 5 + 8 hooks, pointer 4, intelligence 2, focus 2, drag 1, QuartzCore SDF/glass 25, UIFoundation 5, update-rate | | | | | | | | | S | low |

Full item list: `build/modern/uikitseam/all_items.tsv` (1,316 rows), `cluster_summary.tsv`, `sent_selectors.tsv`,
`hooks.json`, `closure_*.json`.

## 4. Clusters in detail

### 4.1 hosting (rank 1, L, high risk)

What 27 does. `UIKit.UIHostingViewBase` is an `NSObject` subclass held by `_UIHostingView` (`_base`). Its state:
weak `uiView`, `delegate: UIHostingViewBaseDelegate`, `viewGraph: SwiftUI.ViewGraphHost`, `safeAreaRegions`,
inherited/override `EnvironmentValues`, `traitCollectionOverride`, update flags (`pendingPreferencesUpdate`,
`allowUIKitAnimations`, `lastRenderTime`, `_updateFidelity`), scene flags (`isEnteringForeground`,
`isExitingForeground`, `isCapturingSnapshots`, `isRotatingWindow`, `isResizingWindow`, `_sceneActivationState`),
keyboard (`keyboardFrame`, `inactiveKeyboardFrame`, `keyboardSeed`, `UICoreHostingKeyboardTrackingElement`),
geometry registration (`registeredForGeometryChanges`, `observedWindow`, `observedScene`). It conforms to
`ViewGraphHostDelegate`, `ViewGraphRenderDelegate`, `RootSceneRegionProvider`, `RootContainerShapeProvider`. 78
Swift members are imported by SwiftUI: `init(viewGraph:configuration:)`, `setUp`, `layoutSubviews`, `didMoveToWindow`,
`frameDidChange`, `transformDidChange`, `tintColorDidChange`, `safeAreaInsetsDidChange`, `contentMarginsDidChange`,
`traitCollectionDidChange`, `_setNeedsUpdate`, `_requestUpdate(after:)`, `renderForPreferences`, `_updateSize`,
`_updateSafeArea(container:keyboardHeight:)`, `_updateEnvironment`, `_layoutSizeThatFits`, `_baselineOffsets`,
`_geometryChanged`, `updateRemovedState`, `tearDown`, `Options`/`Configuration`, and
`UpdateCycle.addPreCommitObserver[OrAsyncMain]`, plus the delegate callbacks (keyboard safe-area transaction,
scene activation changes, "should render for preferences", ...).

How SwiftUI uses it. Every `_UIHostingView.init` builds a `UIHostingViewBase.Configuration`/`Options` and calls
`__UIUpdateAdaptiveRateNeeded()` (22 specializations); `viewGraph.getter` is referenced from 94 functions (focus,
sheets, scene bridges). It is the render loop: no hosting view, no first screen. Hard dependency, hot path.

Direct-call closure inside UIKitCore 27 (07_closure.py): the 316 root functions of the hosting set
(`UIHostingViewBase`, `UICorePlatformViewHost`, `UIPlatformHitTestingManagedView`, `UICoreViewControllerProvider`,
`UICoreSafeAreaHelper`, `UICoreHostingKeyboardTrackingElement`, the two gesture-recognizer factories,
`UICorePlatformColorDefinition`, `UITextInputLayoutControllerBridge`) reach 512 functions, about 103 KB. The UIKit-side
surface they touch is small:

* 17 of the 22 selectors are the base's own `@objc` scene/rotation/snapshot callbacks (`sceneDidActivate`,
  `sceneWillEnterForeground`, `sceneDidBecomeKey`, `windowWillRotateWithNotification:`, ...), registered as
  notification observers. They need the matching notification names: present on iOS 16 are
  `_UISceneDidActivateNotification`, `_UISceneWillDeactivateNotification`, `_UISceneWillEnterForegroundNotification`,
  `_UISceneDidEnterBackgroundNotification`, `_UIWindowWillRotateNotification`, `_UIWindowDidRotateNotification`,
  `__UIWindowSceneDidBeginLiveResizeNotification`, `__UIWindowSceneDidEndLiveResizeNotification`,
  `__UIUpdateSequenceCATransactionCommitItem`, `_UIApp()`, `_UIAnimationDragCoefficient()`. **Missing on 16**:
  `__UISceneDidBecomeKeyNotification`, `__UISceneDidResignKeyNotification`, `_UISceneSystemProtectionDidChangeNotification`,
  `__UIWindowSceneDidUpdateSystemUserInterfaceStyle`, `_UIViewGlassLegibilityDidChangeNotification`,
  `_UIViewGlassTintAmountDidChangeNotification`.
* One genuine 27-only SPI selector: `recordTraitUsage:forTraitEnvironment:insideMethod:withInvalidationAction:additive:`
  (UIKit 27 trait-usage tracking: UIKit calls `invalidateEnvironmentDueToTraitChange` only when a trait the
  environment read has changed).
* `__UIUpdateAdaptiveRateNeeded` is a `swift_once`-cached `BOOL` function. `UpdateCycle.isEnabled` / `.useSetNeedsLayout`
  are cached feature-flag reads.

Proposed seam (two options).
* A (preferred for the classes): carve. Relink the Swift types above out of the iOS 27 UIKitCore image with the same
  pipeline that relinks SwiftUI, into a dylib that exports `$s5UIKit...` exactly (and the ObjC class
  `_TtC5UIKit17UIHostingViewBase`). Keeps vtables, method descriptors, metadata and generic signatures bit-identical,
  which matters because SwiftUI subclasses `UICorePlatformViewHost` (generic Swift superclass of
  `_UIConstraintBasedLayoutHostingView`, which exists on 16) and overrides its methods by method-descriptor symbols.
  Needs: the six notification constants above (strings via `MissingData.c`) plus a shim that posts them from the iOS 16
  window/scene notifications (`UIWindowDidBecomeKeyNotification`, `UISceneDidActivate...`, `traitCollectionDidChange`
  for `UIWindowScene`), no-op `recordTraitUsage...` (iOS 16 invalidates on every trait change), `UpdateCycle.isEnabled =
  false` so the base falls back to the CATransaction/run-loop path (`__UIUpdateSequenceCATransactionCommitItem` exists).
  Open risks: indirect references (witness tables, ObjC class metadata, Swift once-tokens) are not in the direct-call
  closure; arm64e to arm64 conversion of the carved code.
* B (fallback): reimplement in Swift as module `UIKit` with a bridging header (the `Traits.swift` + `Traits.h`
  pattern in `scripts/build_local_compat.py`). The classes must be `open` with library evolution so that method
  descriptors/`dispatch thunk` symbols match; needs access to non-public SwiftUI types (`ViewGraphHost`,
  `ViewGraphRootValueUpdater`, `EnvironmentValues`), so an `@_spi`/swiftinterface for the relinked SwiftUI is
  required. Estimate 1.5-2.5 kLOC.
* `UICorePlatformViewHost` (15 symbols), `UICoreViewControllerProvider` (protocol) and `UICoreSafeAreaHelper` go with A.
  `UICoreTraitCollectionResolutionOptions` (OptionSet, 4 symbols) and `UITraitCollection.coreResolvedTraitCollection(
  environment:wrapper:options:)` are small enough to write by hand (traits cluster).
* `__UIUpdateAdaptiveRateNeeded`: zero-returning thunk (`MissingFunctions.c` style) is enough.

### 4.2 CoreText / text (rank 2, M)

Missing from CoreText (imported by SwiftUICore/SwiftUI): C functions `CTLineGetRunCount` (21 refs),
`CTLineGetRunAtIndex` (50 refs), `CTLineDecorationApplyWithBlock`/`GetFragment`/`GetSegment`/`GetSegmentColor`,
`CTLineHeightToNSParagraphStyleBaselineInterval[Type]`, `CTLineCreateCopyWithAttributeOverrides`,
`CTRunDrawWithAttributeOverrides`, `CTLineGetRangeOfCharacterClusterAtIndex`, `CTFontGetClippingMetrics`,
`CTFontCopyTallestTextStyleLanguageForString`, `CTFontDescriptorGetContentSizeCategoryFromIndex`, two font
attribute constants; Swift types `AttributedString.LineHeight` (61 refs) and `AttributedString.TextAlignment` (47) with
their attribute scopes (`CoreTextAttributes`); `AttributedString.AdaptiveImageGlyph` (40 refs) and
`CTAdaptiveImageGlyph`; `NSAdaptiveImageGlyph`, `_NSTextScaleAttributeName` in UIFoundation.

Use: glyph/line drawing in `Text` (`GlyphContext.drawRun/drawAttachment`, `Text.Layout`), line height and alignment
in the environment (every `EnvironmentPropertyKey` specialization touches the `LineHeight` metadata accessor).
Hot path for any screen with text.

Seam: `CTLineGetRunCount/AtIndex` are two-liners over `CTLineGetGlyphRuns` (CFArray). Decoration functions: return an
empty decoration list (underline/strikethrough rendering degrades) or reimplement from run attributes.
`CTLineHeightToNSParagraphStyleBaselineInterval*`: map `LineHeight` cases to `minimumLineHeight/maximumLineHeight/
lineHeightMultiple`. `LineHeight`/`TextAlignment`/`AdaptiveImageGlyph` and the `CoreTextAttributes` scope are plain Swift
value types: write them in a Swift module named `CoreText` (same technique as module `UIKit`), enum cases and
`Equatable`/`Hashable` witnesses must match the 27 shape (layout read from `swift-dump`). Adaptive glyphs: empty type that
never occurs on iOS 16 text. Kept out of scope: `CTRunDrawWithAttributeOverrides` can draw with the plain `CTRunDraw`.

### 4.3 traits (rank 3, M)

27: `UITraitOverrides` is a real feature (storage with `_traitOverridesWillChange:withApplicator:`,
`_valueForBuiltInTraitWithTraitTokenValue:`, `_traitCollectionByModifyingTraitsCopyOnWrite:`); SwiftUI uses
`UIPresentationController.traitOverrides` (11 refs, `SheetBridge.hostingView`), `UIMutableTraits.userInterfaceStyle.setter`
(13), `SceneBridge.preferencesDidChange` (14 `UITraitOverrides` metadata refs) and the
`UITraitBridgedEnvironmentKey` mechanism (`UITraitCollection._modifyingTraits(environmentWrapper:mutations:)`,
`UITraitResolvesNaturalAlignmentWithBaseWritingDirection`, `UITraitPresentationSemanticContext`,
`_UITraitWindowSceneActivationInteractionPolicy`).

State on this phone: `shims/trait-storage` already exports `UITraitDefinition`, the built-in trait types,
`UIMutableTraits`, `UITraitOverrides`, `traitOverrides` on `UIView`/`UIViewController`/`UIWindowScene`, and the
`UITraitCollection.subscript` getter (26 of the 376). It is a **store only**: `traitOverrides` keeps values in an associated
object and nothing applies them to a view's `traitCollection` or to children, so a SwiftUI sheet that sets
`traitOverrides.userInterfaceStyle` has no effect. Still missing: `UIPresentationController.traitOverrides` (11 SwiftUI refs,
`SheetBridge.hostingView`), the 40 symbols of the new 27 traits and setters (`_headroomUsage`, `navigationTitleAlignment`,
`_glassContainerMorphTarget`, `systemPrefersReducedResourceUsage`, `UITraitPresentationSemanticContext`,
`_UITraitWindowSceneActivationInteractionPolicy`, `UITraitResolvesNaturalAlignmentWithBaseWritingDirection`,
`_barButtonItemMetrics`), `_modifyingTraits(environmentWrapper:mutations:)`, and `sceneCaptureState`/`systemPrefersReducedResourceUsage`
on `UITraitCollection`. Seam: add the new traits (default values from the 27 definitions); make `traitOverrides` effective by
applying stored overrides when resolving `traitCollection` (for view controllers
`setOverrideTraitCollection:forChildViewController:`, for style `overrideUserInterfaceStyle`; other traits need a swizzle of
`-[UIView traitCollection]` plus `traitCollectionDidChange:` propagation); implement `_modifyingTraits` as copy-modify-resolve
(the ObjC half exists in `TraitMutations.m`). Risk: trait-usage tracking semantics; start with "every trait change
invalidates".

### 4.4 scene (rank 4, M)

SwiftUI's `AppSceneDelegate.scene(_:willConnectTo:options:)` (launch path) reads
`UISceneConnectionOptions.subscript<Definition>` (4 refs, the `WindowGroupConfigurationAttributes` specialization);
`SceneNavigationStrategy_Phone` builds `UISceneSessionActivationRequest` (init x2, `subscript.setter`) and calls
`UIApplication.activateSceneSession(for:errorHandler:)` (openWindow/new scenes); `UIWindowSceneActivationRequestOptions.
placement`, `UIWindowScenePlacement.prominent()`. Protocol `UISceneConnectionOptionDefinition` (associated types
`Payload`, `SceneType`, `SceneDelegate`, `SceneDelegateMethod`; default `invokeSceneDelegate`, `didFinishHandling`,
`didFailHandling`). Also classes `UISceneAccessory[Registration]`, `UISceneClosureConfirmation`, `UIMainMenuSystem[Configuration]`
and the Assistive Access session role constant.

Seam: reimplement the protocol and the two structs in module `UIKit` (small: the bodies are 4-528 bytes). Connection-option
subscript returns the payload carried in `UISceneSession.userInfo` / `NSUserActivity` under a private key, `nil` otherwise
(default window). Activation request: forward to `UIApplication.requestSceneSessionActivation(_:userActivity:options:errorHandler:)`
(iOS 13+). Placement setter: no-op. Classes/constants: placeholder classes (`MissingClasses.m`) and strings.
`_sceneRegionsDidChange`: see hooks.

### 4.5 scroll edge effects (rank 5, S)

SwiftUI sends `-[UIScrollView _suspendDidScrollNotifications]` / `_resumeDidScrollNotifications` from its
`UIKitScrollViewBase` wrappers (`_swiftUI_suspend/resumeDidScrollNotifications`; call frequency not determined, but any scroll
view update that uses them would crash on iOS 16) and uses `_UIScrollEdgeEffectContainerProxy` (`SafeAreaBarModifier`, environment
`_scrollEdgeEffectContainerProxy`), `_UIScrollPocketContainerInteraction`, `UIScrollEdgeEffectStyle`, `_hiddenPocketEdges`,
`topEdgeEffect`... Seam: add the two scroll methods as depth-counted no-ops that, on resume, send one
`scrollViewDidScroll:` if suppressed (or plain no-ops); proxy struct and pocket classes are empty stand-ins;
edge-effect properties return a placeholder `UIScrollEdgeEffect` object (stub class). Unrecognized-selector crash risk
without the two scroll methods: high, effort: trivial.

### 4.6 hit testing and gesture containers (rank 6, M)

27 added `_UIHitTestContext` (point, radius, event), `_hitTestWithContext:` and the `_UIGestureRecognizerContainer`
protocol (`_parentGestureRecognizerContainer`, `_childGestureRecognizerContainers`) replacing 16's `_UIGestureOwning`
(`gestureParent`). SwiftUI: `HostingScrollView.PlatformContainer/PlatformGroupContainer`, `HostingUIButton` and `_UIHostingView`
implement and call them; `UIPlatformHitTestingManagedView.managedHitTest(_:with:)` (796 B) and
`managedSecondaryHitTest(with:)` (1,244 B) are Swift protocol extensions in UIKit 27 that `_UIHostingView.hitTest(_:with:)` and
`_hitTest(with:)` call. `__UICurrentHitTestContext()` returns the context of the hit test in progress.

Seam: classes `_UIHitTestContext` (ObjC, 3 properties) and `UIPlatformHitTestingContext`; `__UICurrentHitTestContext` returns
nil; protocol extension methods carve (2 KB) or reimplement; `UIView` category adding
`_parentGestureRecognizerContainer` (nearest ancestor conforming to the protocol, else nil) and
`_childGestureRecognizerContainers` (conforming subviews) so SwiftUI's own tree walks run; `_hitTestWithContext:` default calls
`hitTest:withEvent:` with the context point. On iOS 16 `hitTest:withEvent:` of the hosting view already exists and
dispatches to the managed path, so taps work with radius 0; gesture failure requirements between nested SwiftUI scroll
containers and UIKit gestures degrade (not a launch blocker).

### 4.7 list (rank 7, S-M)

`UIListContentConfiguration.header()/footer()` (9 refs, new spellings; 16 has `plainHeader()/groupedHeader()`),
`UIBackgroundConfiguration.listHeader()/listCell()/listFooter()`,
`UICollectionLayoutListConfiguration.ContentHuggingElements` and setters (6), `UICellConfigurationState`,
`UIViewConfigurationState`, `UIConfigurationState`, `UIContentConfiguration`/`UIContentView` protocol descriptors.
Hooks: 27 `UICollectionViewCell/UITableViewCell/UITableViewHeaderFooterView -_bridgedUpdateConfigurationUsingState:` is
called by UIKit when configuration state changes; SwiftUI's `ListTableViewCell`, `TableGlobalHeader`,
`ListTableViewHeaderFooter` implement it (5 internal callers). Also sent: `_listLayoutItemMaxWidth` on
`UICollectionViewLayoutAttributes`.

Seam: thunks `header()` -> `plainHeader()`/`groupedHeader()` and `footer()` -> `plainFooter()`/`groupedFooter()` by list style
(the iOS 16 overlay exports the old names; a Swift wrapper in module `UIKit`, or an assembly tail-call alias since the struct
is returned indirectly), `listCell()` -> `listPlainCell()`/`listGroupedCell()`, `listHeader()`/`listFooter()` ->
`listPlainHeaderFooter()`/`listGroupedHeaderFooter()`; the content-hugging struct is a plain Swift struct. Hook: swizzle `-[UITableViewCell updateConfigurationUsingState:]` (and collection/header variants) to also
call `_bridgedUpdateConfigurationUsingState:` with `_bridgedConfigurationState` (return the public configuration state);
`_listLayoutItemMaxWidth` as stored associated property.

### 4.8 menus (rank 8, S)

`UIMenu.init(title:subtitle:image:preferredImageVisibility:identifier:options:preferredElementSize:children:)` (23 refs, every
menu/context menu/toolbar menu), `UIAction.init(title:subtitle:image:selectedImage:preferredImageVisibility:identifier:...)`,
`UICommand.init`, `UIKeyCommand.init(title:subtitle:...)`, constants `UIMenuAutoFill`, `UIMenuFindPanel`, `UIMenuNewItem`,
`UIMenuElementImageVisibility`. Hook/selector: `_fulfillIfNecessaryWithInitialResponder:` on `UIDeferredMenuElement`.
Seam: Swift wrappers calling the 16 initializers and ignoring `subtitle`, `selectedImage`, `preferredImageVisibility`
(set `state`/`attributes` as needed); menu identifier constants as strings (existing 16 identifiers for FindPanel/AutoFill
differ: use their own names); `_fulfillIfNecessaryWithInitialResponder:` no-op (or call the existing provider).

### 4.9 bar buttons, navigation, search (rank 9, M)

`UIBarButtonItem._prefersLargeBarMetrics`, `_overrideGlass`, `badge`/`Badge`, `isPaddingRemoved` (`_swiftui_isPaddingRemoved`
category in SwiftUI; already in the selector table), `UIBarButtonItemGroup.fixedGroup/movableGroup/optionalGroup`,
`UIBarButtonItemVisibilityPriority` + constants, `UIBarMinimization` (tab bar minimize behavior), `_UIBarButtonItemMetrics`,
`_UINavigationItemProxy`, `_UISearchSuggestionItemGroup`; selectors `_contentMarginsDidChange` (SwiftUI's hosting view calls super),
`UINavigationItem` subtitle/large subtitle/search placement properties. Seam: associated-object backed stored properties,
`UIBarButtonItemGroup` factories map to `UIBarButtonItemGroup(barButtonItems:representativeItem:)` / `fixedSpaceGroup`,
badge ignored; priority constants as numbers; proxy/search classes as stubs. Navigation visuals stay iOS 16 style.

### 4.10 text input bridge (rank 10, M)

`UITextInputLayoutControllerBridge` (35 symbols, 5 SwiftUI functions: `TextInputBaseView.createBridgeIfNeeded`, `updateLayout`,
`_selectedNSRange`, `TextSelectionInteractionView`): `NSObject` holding `textLayoutManager`, `UITextInputController`
`_inputController` and `_layoutController`, forwarding the whole `UITextInput` position/range API (3.2 KB in UIKitCore 27,
thin wrappers; 16 has `UITextInputController`, `_UITextLayoutControllerBase`, `NSTextLayoutManager`). Selectors SwiftUI sends:
`UITextInputTraits_Private` `intelligenceCursorEnabled`, `preferKeyboardInput` (setters on text fields and the search field;
not in the generated table, add as associated-bool stand-ins), TextKit 2 SPI used by SwiftUICore's text renderer: `-[NSTextLayoutFragment
layoutFragmentWithKeyframe:]`, `-[NSTextLineFragment _renderingAttributeOverridesProvider]`, `-[NSTextAttachment
_showWithBounds:attributes:runRange:textLayoutFragment:inContext:]`, `-[UITextView _willDrawContentOfSurface:withBlock:]`,
`_setNeedsFrameUpdateForCustomRendering`, `-[NSTextLayoutManager setRequiresCTLineRef:]`, `UITextView
_attributesForApplyingFormattingModification:...` (rich text editor), `UITextView.selectedRanges` (Swift).
Seam: carve (cheap) or reimplement the bridge as an NSObject over `UITextInputController` (maps 1:1 to the UITextInput
methods); stand-ins for the intelligence traits; TextKit 2 SPI selectors: no-ops (custom-rendering attachments will not
draw; plain text is unaffected); `selectedRanges` via `selectedTextRange`.

### 4.11 smaller clusters

* **adaptive glyph / attribute scopes** (rank 11-12): `AttributeScopes.UIKitAttributes` is already in libswiftUIKit; the 7
  missing are `adaptiveImageGlyph` pieces and `NSAdaptiveImageGlyph`. Empty stand-in types in modules `UIKit`/`CoreText`.
* **button configuration / glass** (13): `UIButton.Configuration` in 27 is imported as a Swift-native struct (module
  `UIKit`), 12 missing symbols: `glass()`, `prominentGlass()`, `clearGlass()`, `prominentClearGlass()`, `borderless()`,
  `bordered()`, `borderedProminent()`, `plain()`, `title/image/attributedTitle/titleLineBreakMode` setters, `indicator`,
  `CornerStyle.capsule/.dynamic`, `updated(for:)`, `UIButton.init(configuration:primaryAction:)`, `UIButton.configuration`.
  Used by `UIKitButtonAdaptorConstants.resolvedConfiguration()` for non-plain Button styles. Seam: struct that wraps iOS 16
  `UIButton.Configuration` and maps glass styles to `.tinted()/.filled()/.gray()`; also `UISlider.TrackConfiguration` (ticks:
  ignore), `UIImage.init(systemName:variableValue:configuration:)` (ignore variable value),
  `UIImage.baselineOffsetFromBottom`.
* **presentation** (14): `UISheetPresentationController.preferredCornerRadius`, `UISheetPresentationControllerDetent.custom(identifier:resolver:)`
  (16 has the ObjC factory), `UIViewControllerTransition.zoom(options:sourceViewProvider:)` (no zoom on 16: return a stand-in and
  keep the standard push), `_preferredTransition`, split view inspector column widths: stand-ins.
* **a11y**: 6 `NSObject` accessibility properties set from `AccessibilityNode` (`accessibilityExpandedStatus`,
  `accessibilityDirectTouchOptions`, `automationElements`, next/previous text navigation element, zoom actions) and
  `UIAccessibilityTraitToggleButton`, `UIAccessibilityCustomActionCategoryEdit`: associated-object stand-ins; the
  `*Block:` accessibility setters (21 NSObject methods, public iOS 17 API, not sent from code but used by apps) belong in
  the generated selector table.
* **tabs/documents/pointer/intelligence/focus/drag/text formatting/text items/QuartzCore SDF**: placeholder classes and
  constants, `UITraitCollection`-free; none are on the first-screen path. `UITab`/`UITabGroup`/`UISearchTab` (new tab API):
  SwiftUI `UIKitTabBarController` calls `initWithTabs:`; fall back to `viewControllers`.
* **UIFoundation**: `_UIFontTextStyleBody` exists in UIKitCore (retarget). `NSAdaptiveImageGlyph` stub class.
* **QuartzCore**: 10 `CASDF*` classes (glass SDF layers; placeholder classes + zero constants) and 11 constants
  (`kCAFilter*`, `CADynamicRange*`, `kCALayerCornerRadiusAutomaticPill`); `CALayer` setters
  `setPreferredDynamicRange:`, `setPunchoutShadow:`, `setSkipHitTesting:`, `contentsEDRStrength`, `CABackdropLayer.setAllowsFilteredLuma:`
  are stand-ins on `CALayer`. Rendering of glass/EDR is lost.
* **Foundation (Swift)**: `Date.FormatStyle.Attributed`, `Date.AnchoredRelativeFormatStyle`, `DiscreteFormatStyle`,
  `AttributedString.UTF8View/UTF16View/CharacterView`, predicate expression types, `ProgressManager`/`Subprogress`,
  `JSONDecoder` with configuration. Outside UIKit scope: a separate swift-foundation backport. `Text(date, style:)` timers need
  `DiscreteFormatStyle`.

## 5. Selectors SwiftUI sends that iOS 16 UIKit lacks (high confidence)

Full list with receivers in `sent_selectors.tsv`; compact version:

| Selector | Receiver | Seam |
| --- | --- | --- |
| `_suspendDidScrollNotifications`, `_resumeDidScrollNotifications` | UIScrollView | counted no-op |
| `_parentGestureRecognizerContainer`, `_childGestureRecognizerContainers` | UIView, UIWindow | ancestor/subview walk |
| `_bridgedUpdateConfigurationUsingState:` (hook), `_listLayoutItemMaxWidth` | list cells, layout attributes | swizzle `updateConfigurationUsingState:`; associated value |
| `_contentMarginsDidChange` (hook + super), `_safeAreaCornerInsetsDidChange`, `_sceneRegionsDidChange` | UIView, UIViewController, UINavigationController | no-op base; drive from `layoutMarginsDidChange` / `safeAreaInsetsDidChange` |
| `_shouldNotifyGeometryObservers` | UIView | return NO |
| `sceneCaptureState` | UITraitCollection | return 0 (not captured) |
| `isPaddingRemoved`, `setPaddingRemoved:` | UIBarButtonItem | associated bool (already in table) |
| `intelligenceCursorEnabled`, `preferKeyboardInput` (+ setters) | text field/view/search bar | associated bool |
| `accessibilityExpandedStatus`, `accessibilityDirectTouchOptions` | NSObject | associated value |
| `_fulfillIfNecessaryWithInitialResponder:` | UIDeferredMenuElement | no-op |
| `_willDrawContentOfSurface:withBlock:`, `_setNeedsFrameUpdateForCustomRendering`, `layoutFragmentWithKeyframe:`, `_renderingAttributeOverridesProvider`, `setRequiresCTLineRef:`, `_showWithBounds:attributes:runRange:textLayoutFragment:inContext:`, `_attributesForApplyingFormattingModification:...` | UITextView, NSTextLayoutFragment/LineFragment/Manager, NSTextAttachment | no-op / nil |
| `startAndReturnError:` | NSThread | call `start`, return YES |
| `initWithInfo:responder:` | `ClarityUIBackButtonAction` (BSAction subclass, Clarity only) | ignore |

## 6. Ranking: what blocks a basic SwiftUI 27 app

Two different questions: (a) which symbols must exist for dyld to load the relinked SwiftUI at all (all 350 remaining
strong imports, unless the rewriter makes them weak and `MissingFunctions`/`MissingData`/`MissingClasses` answer them);
(b) which pieces must behave correctly to get a window with laid-out, hit-testable, scrolling content. The ranking is for
(b); every item also needs (a).

1. **hosting** (UIHostingViewBase, Options/Configuration, UpdateCycle, UICorePlatformViewHost, delegate protocol,
   `__UIUpdateAdaptiveRateNeeded`): no hosting view, no render. Hot path, 553 referencing functions.
2. **CoreText line/run API and `AttributedString.LineHeight/TextAlignment`**: any `Text`; environment property keys touch
   the Swift types (61 + 47 refs).
3. **traits/environment bridge**: `UITraitOverrides` on presentation controllers, scene bridge, `_modifyingTraits`,
   `userInterfaceStyle` setter (89 refs); drives environment values of the hosting view and sheets.
4. **scene connection options** (`AppSceneDelegate.scene(_:willConnectTo:options:)`): on the app launch path.
5. **scroll-view hooks** (`_suspend/_resumeDidScrollNotifications`): `ScrollView`/`List`/`LazyVStack`; an unrecognized
   selector kills the process on first scroll-view update.
6. **hit testing / gesture containers**: taps and scroll-vs-tap arbitration; first interaction.
7. **list cell configuration** (`header()`, `listCell()`, bridged config hook): `List`, `Form`, settings screens.
8. **menus** (`UIMenu.init` 23 refs, `UIAction.init`): `Menu`, context menus, toolbars, `Picker(.menu)`.
9. **bar buttons / navigation** (`NavigationStack` toolbars, `_prefersLargeBarMetrics`, `_contentMarginsDidChange`).
10. **text input bridge** (TextField/TextEditor/SecureField): login screens; plus TextKit 2 SPI no-ops.
11. Button configuration styles, adaptive glyph, sheets/detents, QuartzCore/UIFoundation constants, then the neutral
    stand-ins (a11y, tabs, documents, pointer, intelligence, drag, text formatting).

## 7. Implementation mechanics recommended

* Swift API in module `UIKit` (compile with `-module-name UIKit -import-objc-header` forward declarations, as
  `Traits.swift`/`Traits.h` do) so mangled names match without aliases. For extensions whose mangling would carry another
  module name, use `aliases.txt` (existing mechanism). For one-line renames (`header()` -> `plainHeader()`), use an assembly
  tail-call alias.
* Classes SwiftUI subclasses or overrides (`UICorePlatformViewHost`, `UIPlatformHitTestingManagedView`): carve from UIKitCore 27
  or compile with library evolution; method descriptors must match.
* ObjC additions: extend `UIKitSelectors.m` pattern with a second table for private/SPI selectors (the generated table is
  built from public headers only, which is why it covers 2 of the 26).
* Weak-NULL class refs/constants: reuse `MissingClasses.m` (31 classes) and `MissingData.c` (name-as-value constants such as
  `UITextFormattingViewController...ComponentKey`).
* Hooks need drivers (swizzles on the iOS 16 equivalents), not just stand-ins: list cell config, margins/safe area,
  scene notifications, trait changes.

## 8. Reproducing

```sh
# inputs (about 250 MB under /tmp/uikitseam)
ipsw dyld extract <ios27 cache> /System/Library/PrivateFrameworks/UIKitCore.framework/UIKitCore -o /tmp/uikitseam/x27 --slide
ipsw dyld objc --sel <ios27 cache> > /tmp/uikitseam/sel27.txt
ipsw class-dump <cache> <image> --headers -o /tmp/uikitseam/cd{16,27}      # per image, see 02_build_objc_index.py
ipsw dyld disass <ios27 cache> --vaddr 0x1900b0000 --count 39000 > /tmp/uikitseam/stubs27b.txt
ipsw dyld extract ... QuartzCore CoreText UIFoundation -o /tmp/uikitseam/xo --slide
bash scripts/modern/uikitseam/run_all.sh
```

Outputs in `build/modern/uikitseam/`: `missing_{UIKit,QuartzCore,CoreText,UIFoundation,Foundation}.tsv`, `present_*.txt`,
`selectors.json`/`selectors_gap.tsv`, `xrefs.json`, `hooks.json`, `closure_*.json`, `clusters.json`, `all_items.tsv`,
`cluster_summary.tsv`, `sent_selectors.tsv`, `cluster_plan.json`, `already_provided.json`.
