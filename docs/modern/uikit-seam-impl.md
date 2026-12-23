# UIKit seam: implementation notes (iOS 27 SwiftUI on iOS 16)

Companion to `uikit-seam.md` (the analysis). This documents what was implemented under `shims/modern/` and how it must be built.

## Build recipe (what the lead's build must do)

Two Swift compilation units, because `UITraitDefinition`/`UIMutableTraits`/`UITraitOverrides` live in `shims/trait-storage/Traits.swift`
(compiled against its own mini ObjC header) and cannot be seen from the unit that imports the real UIKit headers.

1. **Stub module (new step, before both units).** `shims/modern/uikit/stub/*.swift` declares stand-ins for SwiftUI/SwiftUICore types that
   appear in UIKit 27 signatures. It must be built as a module named **`SwiftUICore`** with `-module-abi-name SwiftUI`:
   ```
   swiftc <common flags> <catalyst flags> -module-name SwiftUICore -module-abi-name SwiftUI -emit-module \
       -emit-module-path <work>/SwiftUICore.swiftmodule -emit-object shims/modern/uikit/stub/*.swift -o <work>/stub.o   # stub.o is NOT linked
   ```
   (`-module-abi-name SwiftUI` makes every type mangle as `7SwiftUI...` exactly like Apple's; naming the module `SwiftUICore` replaces the SDK's
   SwiftUICore swiftmodule, which would otherwise be pulled in transitively through AppKit and make the SIL linker reject same-named inlinable
   functions with mismatching stub types.) The existing `-I <work>` flag already makes it visible.
2. **Unit B, the UIKit seam** (existing glob `shims/modern/swift/UIKit/*.swift`): add
   `-Xfrontend -import-underlying-module -import-objc-header shims/modern/uikit/UIKitSeam.h` to its swiftc line.
   `-import-underlying-module` is what makes the SDK's ObjC UIKit headers visible inside a module that is itself called UIKit.
3. **Unit A, traits** (replaces the current `traits.o` step): compile `shims/trait-storage/Traits.swift` **and**
   `shims/modern/uikit/TraitsPlus.swift` in one swiftc invocation with the *catalyst* flags (not `desktop`), `-I <work>`,
   `-module-name UIKit -import-objc-header shims/modern/uikit/TraitsPlus.h` (TraitsPlus.h imports Traits.h), then `target_platform(obj)`.
4. **C/ObjC:** the existing `rglob('*.m')` / `rglob('*.c')` under `shims/modern` picks up `shims/modern/uikit/*.m|.c` (`.h` and `stub/` are ignored).
5. **Guard in `build_modern_compat.py`:** `ui_bound()` rejects objects that reference `7SwiftUI`/`11SwiftUICore` symbols. The seam objects
   (`modern_UIKit.o`, `traits.o`) intentionally reference SwiftUICore exports (`ViewGraphHost`, `EnvironmentValues`, ...), so those two objects must be exempted
   (they bind flat at load time to `/usr/lib/encore27/SwiftUICore.dylib`). Every such undefined reference was checked to exist in the relinked exports.

Checked with `/tmp/uk/check.sh` equivalents: all `$s7SwiftUI...` undefined references of the seam objects exist in `build/modern/manifest.json` exports.

## Host cluster (hosting, traits, hit testing)

* `TraitsPlus.swift` (unit A): `UITraitBridgedEnvironmentKey` (mangled as `SwiftUI.` via `@_originallyDefinedIn`), the eight new trait definitions (3 of them named by SwiftUI),
  `UIMutableTraits` setters, `UITraitCollection._modifyingTraits(environmentWrapper:mutations:)`, `systemPrefersReducedResourceUsage`, `_activationInteractionPolicy`,
  `UIPresentationController.traitOverrides` (same storage scheme as `UIViewController.traitOverrides`), `UICoreTraitCollectionResolutionOptions`,
  `UITraitCollection.coreResolved{BaseEnvironment,TraitCollection,GlassMaterialEnvironment}`, `EnvironmentValues.core{Get,Set}BridgedValue`, `coreInheritedTraitCollection`,
  and the `UICorePlatformBridgedEnvironmentKeyDefinition` subclass (the crash site `EnvironmentValues._configureForPlatform`).
  Design: the resolved `UITraitCollection` is stored in a hidden environment key; every bridged key reads/writes through it
  (`K.read(from:)`/`K.write(to:value:)`), so one store backs colorScheme, dynamic type, size classes, layout direction, ...
* `Host_Base.swift`: `UIHostingViewBase` (+`Options`, `Configuration`, `UpdateCycle`, `UIHostingViewBaseDelegate` with the delegate defaults) following the flows of UIKitCore 27
  (disassembled): `setUp` wires `ViewGraphHost.renderDelegate/delegate`, `didMoveToWindow`/scene observers, `layoutSubviews` -> `ViewGraphRootValueUpdater.render`, `_setNeedsUpdate`,
  `_requestUpdate(after:)`, geometry/safe-area/trait notifications -> `invalidateProperties`, keyboard safe area, `isHiddenForReuse`, `tearDown`, `updatesWillBeVisible`.
  It conforms to `ViewGraphHostDelegate`, `ViewGraphRenderDelegate`, `RootSceneRegionProvider`, `RootContainerShapeProvider` (witness layouts verified against SwiftUICore's method descriptors).
* `Host_PlatformHost.swift`: `UICorePlatformViewHost<A>` (generic, `_UIConstraintBasedLayoutHostingView` subclass), `UICoreViewControllerProvider`,
  `UIPlatformHitTestingContext`, `UIPlatformHitTestingManagedView` (+`managedHitTest` = system hit test, `managedSecondaryHitTest` = nil).
* `Host_Misc.swift`: `Transaction.currentUIViewTransaction` (nil), `Animation.uiViewAnimation`, `UIView.animate(bridgedAnimation:)`, `_UIScrollEdgeEffectContainerProxy`,
  `EnvironmentValues._scrollEdgeEffectContainerProxy`, `View._uiScrollEdgeEffectTagReceiver()` (identity).
* `HostLate_BarMetrics.swift`: `UITraitCollection._barButtonItemMetrics` (nil); needs `_UIBarButtonItemMetrics` from the Controls slice, so it only compiles in the whole-module build.
* `Host_Hooks.c`: `__UIUpdateAdaptiveRateNeeded` -> false. `Host.h`: private ObjC value types.

### Known gaps / neutral behaviour (Host)
* `UIHostingViewBase.setUp` does **not** register the gesture-recognizer-container / component-recognizer / core-interaction-responder factories
  (`ViewGraphHost.setGestureRecognizerContainerFactory<A>` etc.); SwiftUI gestures need those. UIKitCore 27 passes `_UIGestureRecognizerContainerFactory`,
  `_UIComponentGestureRecognizerFactory` metatypes. Highest-value follow-up (needs the three factory protocols mirrored in the stub module).
* `_updateEnvironment(_:)` does not yet fill idiom, asset catalog configuration, rendering root view, accent/tint colour, tintAdjustmentMode, low power mode, glass diffusion, appearsActive
  (UIKit 27 sets them through internal EnvironmentValues setters: add them to the stub module and set them in `Host_Base.swift`).
* `UICorePlatformViewHost`: layout traits, baseline offsets, hit testing options, safe area propagation, nested hosts are neutral.
* `UICorePlatformViewHost.__allocating_init(coder:)` method descriptor is not produced (a Swift override of an ObjC `initWithCoder:` has no descriptor; Apple declares a separate Swift init).
* The carve alternative (relinking UIKitCore 27's `UIKit` Swift module with relink27) remains the high-fidelity route for the hosting classes (about 100 KB of code).

## Other slices (summary of what exists; details in the file headers)

* **Cells** (`Cells_ListConfig.swift`, `Cells_Extensions.swift`, `stub/Cells_Protocols.swift`): 134 of the 149 symbols in this cluster are already exported by iOS 16
  `libswiftUIKit.dylib` (`UICellAccessory`, `UIListContentConfiguration`, ... exist there as Swift types with the same mangled names). EncoreModern16 re-exports it, so only the genuinely
  new members are defined (`listCell/listHeader/listFooter`, `header()/footer()`, content-hugging elements, sidebar header/footer configuration, ...) as extensions on stand-ins declared with
  `@_originallyDefinedIn(module: "UIKit", ...)`. `_bridgedUpdateConfigurationUsingState:` is already called by the iOS 16 cells (verified in the 20H392 cache): no driver needed.
* **Controls**: menu/action/command/key-command initializers, bar button metrics/badge/groups, scene activation extras, glass button configurations (forwarded to the overlay's
  `gray()/filled()/plain()/tinted()`), accessibility block setters, `NSAdaptiveImageGlyph`. Only the 55 symbols not in `libswiftUIKit` are defined.
  Optional `-D ENCORE_CONTROLS_UIKITATTRIBUTES_SHADOW` adds the 5 `AdaptiveImageGlyphAttribute` symbols but also 6 duplicates of the overlay's `UIKitAttributes`: link with
  `-unexported_symbols_list shims/modern/uikit/Controls_UIKitAttributes.unexport` if enabled.
* **Scene**: scene connection options (`UISceneConnectionOptionDefinition` family, payload carried as JSON in `NSUserActivity.userInfo`), activation requests, 28 placeholder/real ObjC
  classes, 22 constants, base selectors (`_suspendDidScrollNotifications`, `_sceneRegionsDidChange`, ...). `NSCollectionLayout{Size,Dimension,Section,BoundarySupplementaryItem}` need no definition
  (real iOS 16 classes reached through UIKitCore/CollectionViewCore: retarget only).
* **Text**: `UITextInputLayoutControllerBridge` over iOS 16's `UITextInputController`/`_UITextKit2LayoutController`, plus the TextKit-2 SPI selectors.

## Accounting (against `build/modern/stage/missing.json["UIKit"]`, 625 symbols)
* 25 were already in `EncoreModern16` before this work; 243 more of the list are exported by the re-exported iOS 16 `libswiftUIKit.dylib` (the lead's compat-export check does not see re-exports,
  so the list overstates what is missing).
* 357 are genuinely missing; this work defines 347 of them. Remaining: the 5 `AdaptiveImageGlyphAttribute` symbols (opt-in flag above), 4 `NSCollectionLayout*` classes (retarget only),
  `UICorePlatformViewHost.__allocating_init(coder:)` method descriptor, and none else of the Host slice.
* Other libraries' gaps (CoreText 47, Foundation 179, QuartzCore 25, UIFoundation 5) are outside this work.

## Overlay gaps (UIShape, hover effects, LayoutRegion, UITextItem.Content, ...)

`shims/modern/swift/UIKit/Gaps_{Shape,Layout,Misc}.swift`, `shims/modern/uikit/Gaps.{h,m}` and `Gaps_Forwarders.s` provide the UIKit part of the 48
names in `build/modern/overlay-gaps.txt`; the other frameworks and the approximations are described in `docs/modern/overlay-gaps.md`.
