# SwiftUI 27 rendering path on iOS 16 / A11

Date: 2026-12-20. Offline analysis only (no phone access). Inputs: iOS 27.2.1 (24B156) arm64e cache, iOS 16.7 (20H392)
arm64 cache, the SwiftUI/SwiftUICore/AttributeGraph dumps in /tmp/h27/x, `rewrite_app.ios16_exports`, and earlier
notes on running iOS 27's own Metal stack.

Everything below is "verified" (static evidence reproduced by a script in `scripts/modern/rendering/`) unless marked
"inferred" or "needs device".

## 0. Decision

1. **Port RenderBox 27** as a relinked, standalone, in-process dylib (option a) and **run it CPU-only**
   (`RB_DISABLE_GPU=1`, so `RBDevice` reports unsupported and SwiftUI uses `RBNullDevice` and CGContext rendering).
   Do not bring up RenderBox's Metal path. Reasons:
   - RenderBox 27 is pure in-process code (no xpc/bootstrap/mach_msg imports) and needs only 97 small symbols
     that iOS 16 lacks, almost all of them constants (section 1.3).
   - Keeping RenderBox 16 (option b) means re-implementing 63 C functions, 9 classes and about 108 selectors that
     SwiftUICore sends to RenderBox classes, and most of them are renderer features (mesh gradients, shaders, variable
     blur, symbol animator, render-thread animation), not thin wrappers (section 2.2).
   - The GPU path cannot be used on iOS 16 Metal without a shader-compiler solution: RenderBox 27 ships AIR
     (`default.metallib`) and the iOS 16 Metal framework rejects newer language versions
     (string in iOS 16 Metal: "Function %@ is using language version %u.%u which is incompatible with this OS").
     Encore got around this only by running iOS 27 Metal + the iOS 27 G9/G12 compiler, which is out of bounds here
     because Metal talks to MTLCompilerService and the kernel drivers (section 3).
2. **Liquid Glass: switch it off at the SwiftUI level** (option c). SwiftUICore has an explicit enablement function,
   `Solarium.enablement(_:)`, with a user-defaults kill switch and an Info.plist opt-out. Provide inert stubs for the
   QuartzCore SDF classes SwiftUICore links against. Real glass needs `CASDFLayer` and glass filters in the render
   server (backboardd), which is iOS 16 here and cannot be changed (section 4.4).
3. **Symbols**: phase 1 shims on iOS 16's CoreUI (lookup selectors, stub `CUIVectorGlyphLayer`), phase 2 a relinked
   CoreUI 27 with renamed ObjC classes, plus the iOS 27 CoreGlyphs data (not in the dyld cache). SFSymbols 27 and
   Symbols 27 are small in-process libraries and relink directly.
4. **QuartzCore additions**: 96 missing symbols in total (25 for SwiftUI, 73 for RenderBox, 2 overlap). All are
   string/enum constants or classes that only matter for glass/HDR. Constants plus no-op categories are enough.

## 1. RenderBox 27 versus RenderBox 16

Scripts: `rb_compare.py`, `rb_objc_diff.py`, `rb_selector_gap.py`. Data: `build/modern/rendering/rb_*.txt|json`.

### 1.1 Exports and classes

| | iOS 16 (20H392) | iOS 27 (24B156) |
|---|---|---|
| binary size | 1.3 MB | 2.8 MB (376k instruction words) |
| exported symbols | 204 | 347 |
| exported ObjC classes | 16 | 25 |
| ObjC types in class-dump (classes + protocols) | 35 | 63 |

- 145 new exports (127 C functions/data, 9 classes + 9 metaclasses), 2 removed
  (`_RBImageMakeCUIVectorGlyph`, `_RBPathStorageMove`, neither imported by SwiftUI 27).
- 9 new exported classes: `RBAnimation`, `RBAnimationSequencer`, `RBAnimationSequencerEffects`, `RBEncoderSet`,
  `RBLayerGroup`, `RBShader`, `RBShaderLibrary`, `RBSymbolAnimator`, `RBSymbolLayer`.
- ObjC methods: +401 across new and shared classes, -23. Shared classes that grew: `RBDevice` +21,
  `RBDisplayList` +37, `RBDrawable` +18, `RBLayer` +13, `RBTransitionEffect` +10, `RBFill` +6, `RBShape` +5, and others
  (full list: `rb_objc_diff.txt`). Removed classes: `RBFilteredDisplayListContents`, `_RBDrawableDelegate`.
- Layer contents changed: RB16's `RBLayer` shares surfaces through a `CAContext` (`SharedSurfaceUser`); RB27 uses
  `RBSurfaceContents`/`RBImageQueueContents`, which implement QuartzCore's `CARenderValue` protocol
  (`CA_copyRenderValue`, `CA_prepareRenderValue`, `CA_copyRenderValueWithColorspace:`). iOS 16 QuartzCore contains all
  those selector names, and every C entry point RB27 uses for it (`CAImageQueue*`, `CARenderRetain/Release`,
  `CAIOSurfaceCreateDefault`) exists on iOS 16. Whether iOS 16's `CALayer` accepts such contents objects is
  inferred, needs device.

### 1.2 The 68 missing entry points SwiftUI 27 uses

SwiftUI + SwiftUICore import 174 RenderBox symbols, 68 are absent from iOS 16 RenderBox (AttributeGraph imports none).
All 68 exist in RenderBox 27. The list with demangled names is `rb_swiftui_missing_68.txt`. What they are for:

| Group | Count | Feature |
|---|---|---|
| `RBSymbolAnimator` class and `RBSymbolAnimation*`/`RBSymbolUpdate*` functions | 35 | SF Symbol effects (bounce, pulse, variable color, wiggle, rotate, breathe, replace, appear/disappear, draw on/off) and layered symbol drawing |
| `RBAnimation`, `RBScheduleAnimationHandler`, `RBCancelAnimationHandler`, `RBDisplayListInterpolatorAnimation`, `AddAnimationStyle` | 5 | animations that run in RenderBox's animation thread |
| `RBShader`, `RBShaderLibrary`, `AddShaderFilter`, `AddShaderFilterLayer` | 4 | Metal shader effects (`colorEffect`, `layerEffect`, `distortionEffect`, `ShaderLibrary`) |
| `AddVariableBlurFilter`, `AddVariableBlurLayer` | 2 | variable (masked) blur |
| `AddDistanceFilter2`, `AddCAFilter`, `AddRGBACurvesFilter` | 3 | SDF distance filter (glass text), CAFilter pass-through, RGBA curves |
| `AddRotationStyle`, `AddRotation3DStyle`, `AddAffineTransformStyle`, `AddPathProjectionStyle`, `AddPlaceholderStyle`, `AddStyle`, `AddShadowStyle3`, `SetAttribute` | 8 | new display-list styles |
| `ClipShape2`, `DrawDisplayList2`, `DrawLayerByReference`, `DrawPlaceholder` | 4 | new drawing variants (redaction/placeholder, layer references) |
| `RBEncoderSet`, `RBDecoderCreateCGFontWithData` | 2 | display-list archiving with font subsets and shader libraries |
| `RBColorMakeGradient`, `RBColorNull`, `RBImageRendererTargetHeadroom`, `RBPathApplyLines`, `RBPathStorageGetCGPath` | 5 | colors, HDR headroom, path utilities |

The 106 symbols that exist on both sides are not a safe base either. The C entry points keep names but not
internals: for example `RBDrawingStateInit` keeps a two-word handle but its implementation object grew (field at
+0x140 on iOS 16 is at +0x170 on iOS 27), so the display-list formats and semantics behind them changed too.

### 1.3 What RenderBox 27 itself imports

Linked libraries: CoreImage, CoreText, IOSurface, ImageIO, Accelerate, CoreFoundation, CoreGraphics, Foundation, Metal,
QuartzCore, libc++, libSystem, libobjc. **No MetalPerformanceShaders, no UIKit.**

| Provider | Imports | Missing on iOS 16 | What is missing |
|---|---|---|---|
| QuartzCore | 137 | 73 | 70 `kCAFilter*` parameter-name constants (glass/blur/refraction/shadow inputs) and `CAToneMapMode{Automatic,IfSupported,Never}` |
| CoreGraphics | 374 | 14 | EDR/headroom API (`CGColorCreateWithContentHeadroom`, `CGColorGetContentHeadroom`, `CGImageGetContentHeadroom`, `CGImageSetHeadroom`, `CGContext{Get,Set}EDRTargetHeadroom`, `CGGStateGetEDRTargetHeadroom`), `CGColorSpace{GetID,CreateWithID,CopyFromIOSurface}`, `CGPathIsPrimitive`, 3 `kCGImage*` constants |
| IOSurface | 38 | 1 | `kIOSurfaceContentHeadroom` |
| Accelerate | 28 | 1 | `vImageSepConvolve_ARGB8888` (the vDSP/`vv` names that `ios16_exports` flags are false positives: they live in libvDSP/vecLib tbds) |
| libSystem | 131 | 4 | `malloc_type_{malloc,calloc,realloc,free}` |
| libc++ | 50 | 4 | typed `operator new/new[]/delete/delete[]` (`__type_descriptor_t`) |
| Metal | 24 | 0 | |
| CoreImage | 13 | 0 | `CIContext`, `CIImage`, software-renderer context options |
| CoreText, CoreFoundation, Foundation, ImageIO, libobjc | 7 / 78 / 20 / 6 / 37 | 0 | |

- **Daemon use: none.** There is no import matching `xpc*`, `bootstrap_*`, `mach_msg*` or `NSXPC*` in RenderBox 27
  (also none in CoreUI 27, SFSymbols 27, Symbols 27). Strings contain only `com.apple.RenderBox*` queue and log names.
  It touches QuartzCore, IOSurface and Metal in-process, so it is a port candidate under the project rule.
- vImage use (28 imports: affine/perspective warp, convolve, premultiply, table lookup) plus CoreImage's software
  renderer is the CPU filter implementation, which is why the CPU path is complete enough to be useful.
- Selectors RenderBox 27 sends that no iOS 16 selector table knows: 46 (`rb_selector_gap.txt`, a weak test: a selector that exists anywhere in the scanned iOS 16 images is not listed). 29 are CoreUI vector
  glyph accessors (symbol animator), 4 are QuartzCore (`displayLinkWithSystemIdentifier:target:selector:`,
  `setContentsMaximumDesiredEDR:`, `setToneMapMode:`, and `event`), 1 is `supportsBackgroundAppRole`, the rest (12) are RenderBox's own protocol selectors or
  properties of classes outside the images scanned.
- Instruction set (`isa_scan.txt`): RenderBox 27 contains 0 `FJCVTZS`, 108 `LDAPR`/`LDAPRB`/`LDAPRH` (ARMv8.3 RCpc,
  not on A11, rewrite to `LDAR`), 4 possible FRINT32/64 hits (unchecked), and the usual PAC forms (6400 `pacibsp`-style,
  3673 `retab`, 493 `braa/blraa`) that the relinker already has to remove. SwiftUICore has 5 LDAPR sites. CoreUI 27 has 1.

## 2. Options

### 2.1 (a) Port RenderBox 27

- Needed from the compat dylib: the 97 symbols in section 1.3, nearly all constants or trivial forwarding. Full list
  in `worklist.tsv`.
- Running RenderBox 27's GPU path on iOS 16's Metal is a separate question (section 3). The CPU path is what Encore
  already uses in places where the GPU path is wrong on A11: `RB_DISABLE_GPU=1` in Settings (Swift Charts drew blank
  plots from RenderBox image queues on the iPhone X) and in CollectionsPoster.
- SwiftUI 27 already falls back to the CPU renderer by itself: `SDFLayer.update` uses `[RBNullDevice sharedDevice]`
  when `+[RBDevice sharedDefaultDevice]` is nil (Encore `glass_parity_report.md` 2.1). Most ordinary SwiftUI drawing
  is `RBDrawingState*` over a CGContext (`RBDrawingStateFromCGContext` is one of SwiftUICore's imports), with RenderBox
  as a CoreGraphics translator (374 CoreGraphics imports).
- Risks: (1) iOS 16's RenderBox is imported by SwiftUI 16, CoreChartSwift (Swift Charts), ChronoKit and
  ComplicationDisplay; if any is loaded it registers the same `RB*` class names. Charts/CoreChartSwift must be
  redirected to RB27 as well, or never load the iOS 16 copy. (2) CPU drawing costs CPU for large animated scenes
  (Encore's posterrb README says so). (3) `RBLayer` with no device behaves correctly only by Encore's evidence
  (Settings, CollectionsPoster); a probe is needed.

### 2.2 (b) Keep RenderBox 16, add the 68 entry points

Rejected. The 68 symbols are the visible part. In addition SwiftUICore sends 108 selectors to RenderBox classes that
no RenderBox 16 class implements (`RBDisplayList -setValue:forAttribute:`, `-hitTest:options:...`,
`RBFill -setMeshGradientType:...`, `-setAngularGradientCenter:...`, `-setShader:bounds:flags:`, `-setHeadroom:`,
`RBTransitionEffect -setInsertAnimationIndex:`, `RBLayer -setDisplayHeadroomLimit:`, the whole `RBAnimation`,
`RBSymbolAnimator`, `RBShader`, `RBPlaceholder*`, `RBDisplayListInterpolator` surfaces, etc.). Computed in this
task: of 1099 SwiftUICore selrefs, 235 are implemented by RB27 classes and 108 of those by no RB16 class.
Only a handful of the 68 are thin wrappers (`ClipShape2`, `DrawDisplayList2`, `AddShadowStyle3`, `AddStyle`: easy
forwards). The rest need new display-list opcodes, a rasterizer for mesh gradients, a symbol layer engine, a shader
object model, variable blur, and a render-thread animation system. That is a reimplementation of most of what RB27
added (+1.5 MB of code), with no reference binary to test against. Estimate: Very hard (months), not recommended.

### 2.3 (c) Other approaches

- **Feature flags for glass**: yes (section 4.4).
- **Forcing "non-RenderBox" paths in SwiftUI**: not available. SwiftUICore has no `RB_*` or "use CoreGraphics" switch
  (the only environment strings are `SWIFTUI_ASSERT_LOCKS`, `SWIFTUI_PRINT_TREE`, `SWIFTUI_VIEW_DEBUG`, `SWIFTUI_TRACE`
  and similar debug flags, no renderer selector). The rendering interface is the `RBDrawingState*` C API itself, so
  RenderBox is always in the path; what can be chosen is its device (GPU or `RBNullDevice`).
- RenderBox environment knobs (strings in the binary): `RB_DISABLE_GPU`, `RB_DISABLE_CG_COMPRESSED_SURFACES`,
  `RB_DISABLE_SUBSURFACE`, `RB_FUNCTION_POINTERS`, `RB_USE_BINARY_ARCHIVE`, `RB_UBER_SHADER`, `RB_TEXTURE_SWIZZLE`,
  `RB_FRAGMENT_WRITES`, `RB_MAX_TEXTURE_SIZE`, `RB_USE_HEAPS`, `RB_SAVE_ARCHIVES`, `RB_DEBUG_ERRORS`, `RB_SCHEDULER`,
  and more. `RB_DISABLE_GPU=1` is the one that matters.

## 3. Metal on A11 and why the GPU path is out of scope

### 3.1 What RenderBox 27 asks of Metal

- API surface is Metal 3-era and exists on iOS 16: 243 of its selectors are defined on Metal 27 classes and only 12
  are missing from Metal 16's class-dump, all MTL4 or extended indirect-render-command setters, irrelevant on Apple4
  (`rb27 vs metal16`, run in this task). Imports from Metal: 24, all present on iOS 16. It uses `supportsFamily:`,
  `supportsFunctionPointersFromRender`, `readWriteTextureSupport`, `newFunctionWithDescriptor:`, binary archives,
  stitched functions (`newLibraryWithStitchedDescriptor:`), visible function tables, linked/private functions, heaps,
  events.
- Only RenderBox calls `supportsBackgroundAppRole`; Encore's agxshim answered NO, which made RenderBox think every
  process is in the background and return nil images. On iOS 16 Metal the selector is simply not implemented and
  RenderBox falls back to the kernel background state (`proc_pidoriginatorinfo`), so nothing to do.

### 3.2 A11 limits that Encore had to deal with (iOS 27 Metal on the iOS 16 AGXMetalA11 driver)

From `agxshim.m`, `gpu_shim_report.md`, `glass_parity_report.md` 2.4, `mercfix/README.md`. A11 reports feature profile 5,
Metal family Apple4 (RenderBox "level 4"):

| Missing or different on A11 | Consequence for RenderBox 27 |
|---|---|
| No function pointers | `RB_FUNCTION_POINTERS` defaults to 0; stitch functions are linked statically through `MTLLinkedFunctions.privateFunctions`. iOS 16 RenderBox never did this, so it is the least tested pipeline-compile path (Encore: "untested, `rbprobe2` will name it") |
| No residency sets, no `MTL4` | Metal 4 and residency selectors are gated or stubbed |
| No sparse placement, no heap detach, no GPU BVH/ray tracing, no mesh shaders, no depth-bounds test, no dynamic attribute stride | Not used by RenderBox on this level |
| `supportsExtendedIndirectRenderCommand` NO | RenderBox's ICB setters (17) stay unused |
| Lossless-compressed `&BGA` IOSurface textures fail in the A11 driver | `nextDrawable` returns nil (`mercfix`); `CA_DISABLE_FRAMEBUFFER_COMPRESSION=1`; `RB_DISABLE_CG_COMPRESSED_SURFACES` exists for input images |
| System metallibs only carry `applegpu_g12p` slices | Everything compiles from AIR at runtime (harmless "unable to find ... slice" warnings) |
| No `supportsBackgroundAppRole` | see 3.1 |

The luma/compute notes in the Encore reports (SIMD-group kernels, tile luma) concern QuartzCore in the render server,
which is backboardd on iOS 16 here, so they do not apply.

### 3.3 Why the shader compile is the blocker on iOS 16

- RenderBox loads `default.metallib` (AIR) from its bundle (string `unable to find default.metallib in %s`; RB16 uses
  `newLibraryWithFile:error:`), and Encore's rootfs mtree shows `default.metallib` and `archive.metallib` for
  RenderBox 27. Encore reports AIR 2.9 for iOS 27 system shaders.
- iOS 16 Metal contains the checks "Function %@ is using language version %u.%u which is incompatible with this OS" and
  "Function %@ has a deployment target (0x%08X) which is incompatible with this OS". Even if those were bypassed,
  the AIR still goes to the iOS 16 MTLCompilerService (a separate process, `com.apple.MTLCompilerService`), whose
  LLVM predates the iOS 27 bitcode (inferred; needs a one-call device probe: `newLibraryWithData:` on RenderBox 27's
  metallib in an iOS 16 process).
- Encore avoids this by running iOS 27's Metal and compiler and translating to the iOS 16 driver (agxshim). That is
  "Metal talks to daemons and kernel drivers", so it stays iOS 16 here, and loading two Metals into one process would
  collide on class names (Encore's own shim report lists this risk for IOGPU).
- `default.metallib` itself is not in the dyld cache, and the iOS 27 root filesystem was not at hand,
  so the AIR could not be inspected here.
- Same limit applies to SwiftUI `Shader`/`ShaderLibrary`: they carry the app's own metallib, built for iOS 17+ language
  versions. Treat these effects as unavailable (RBShader returns no pipeline; the effect is skipped).

Possible later GPU routes, all Very hard: (1) AIR downgrader for RenderBox's shader functions;
(2) harvest A11 binary archives on an Encore phone with `RB_SAVE_ARCHIVES` and hope the iOS 16 driver accepts them
(it verifies the compiler hash); (3) ship an iOS 27 compiler plugin in-process. None is needed for a first working
SwiftUI.

## 4. Rendering-adjacent pieces

Script: `swiftui_imports.py` (per-provider table in `swiftui_missing_by_provider.json`).

### 4.1 CoreUI (13 missing) and SF Symbols

Missing from SwiftUICore: class `CUIVectorGlyphLayer` and 12 `_CUIVectorGlyphContinuous{Size,Weight}*` constants
(3 sizes, 9 weights). Selectors also missing from iOS 16 CoreUI (`swiftui_selector_gap.txt`): 5 CUICatalog lookups
(`namedVectorGlyphWithName:...glyphContinuousSize:glyphContinuousWeight:...locale:` and the discrete variant with
`locale:`, `imageWithName:...locale:`, `namedVectorImageWithName:...locale:` twice) and about 29 `CUINamedVectorGlyph`
accessors RenderBox's symbol animator sends (`hierarchicalLayers`, `paletteLayers`, `monochromeLayers`, `metricCenter`,
`rotationAnchor`, `symbolDefaults`, `fillStyle`, `glyphContinuousSize/Weight`, `canBeInterpolatedWith:`, ...).

- CoreUI 27 is much bigger in the vector-glyph area: 165 classes versus 134 on iOS 16; `CUINamedVectorGlyph` +94 methods
  (continuous weight/size interpolation, layer stacks, draw attachments, variable draw), 25 new classes
  (`CUIVectorGlyph*`, `CUIEncapsulatedVectorGlyph`, `_CUIThemeVectorGlyphRendition`, icon layer stacks).
- CoreUI 27 imports are satisfiable: 0 xpc; missing on iOS 16 only `CGPathCreateWithContinuousRoundedRect`,
  `CGSVGDocumentSetPreferredColorSpace`, `CGSVGShapeNodeCreateCGPath`, and vDSP/vv names that are false positives.
- **Decision**: phase 1 shims on iOS 16 CoreUI: forward the lookups to the iOS 16 signatures (drop `locale:`, map
  continuous weight/size to the nearest discrete value), stub `CUIVectorGlyphLayer` and the constants. Static symbols
  work, symbol effects are off. Phase 2: relink CoreUI 27 into its own dylib with renamed ObjC classes (UIKit 16 keeps
  CoreUI 16; same-named classes in two images would resolve to the shared-cache copy). Difficulty Hard.
- New symbols and new symbol data (SF Symbols 5-7) live in `CoreGlyphs.bundle` in the iOS 27 system volume; it is
  not in the cache, so it needs the iOS 27 rootfs. Apps' own catalogs are read by whichever CoreUI is used.
- SFSymbols 27 (1.9 MB, 4 missing Swift getters: `symbol_order`, `nofill_to_fill`, and the `private_` pair) and
  Symbols 27 (public `NSSymbolEffect` API; its 12 RenderBox imports are all in RB27) are small in-process libraries:
  relink them with the family. Symbols was already on the project's unmapped-library list.

### 4.2 CoreText (47 missing)

30 are the Swift overlay inside CoreText (`AttributeScopes.CoreTextAttributes`: `LineHeight`, `Alignment`,
`AdaptiveImageGlyph`) plus `CTAdaptiveImageGlyph` (31 including the class). 16 are C: `CTLineGetRunCount/GetRunAtIndex`,
`CTLineGetRangeOfCharacterClusterAtIndex`, `CTLineHeightToNSParagraphStyleBaselineInterval[Type]`,
`CTFontDescriptorGetContentSizeCategoryFromIndex`, two `kCTFont*Attribute` constants (8 easy), and
`CTRunDrawWithAttributeOverrides`, `CTLineCreateCopyWithAttributeOverrides`, `CTLineDecoration*` (4),
`CTFontGetClippingMetrics`, `CTFontCopyTallestTextStyleLanguageForString` (8 hard). UIFoundation adds 5
(`NSAdaptiveImageGlyph`, `NSTextScaleAttributeName`, ...). This is text layout rather than RenderBox; listed for
completeness.

### 4.3 QuartzCore (25 for SwiftUI)

```
CADynamicRange{Standard,ConstrainedHigh,High}                     3  constants (HDR)
CASDFLayer, CASDFElementLayer, CASDF{Fill,GlassDisplacement,GlassHighlight,
  GradientContour,Gradient,KeyFillHighlight,Output,Shadow}Effect   10 classes (glass)
kCASDFElementLayer{ModeBounds,ModeContents,OperationSubtraction,Union}  4  constants (glass)
kCAFilter{ChromaticAberrationMap,DisplacementMap,EDRGainMultiply,InputAllowsGroup,
  InputBackdropAware,InputSourceSublayerName,PlusDIgnoreAlpha}     7  constants
kCALayerCornerRadiusAutomaticPill                                  1  constant
```

(`CAMeshTransform` is not used by SwiftUI 27.) Selectors on existing classes that SwiftUICore calls and iOS 16 lacks:
`CALayer -setPreferredDynamicRange:`, `-contentsEDRStrength`, `-contentsCDRStrength`, `-setContentsMaximumDesiredEDR:`,
`-setToneMapMode:`; `+[CADisplayLink displayLinkWithSystemIdentifier:target:selector:]`;
`-[CAPresentationModifierGroup flushWithTransactionAndTargetTime:]` (iOS 16 has `flushWithTransaction`);
`-[CABackdropLayer setAllowsFilteredLuma:]`; and about 40 `CASDF*` property setters (`setKeyAmount:`, `setFillSpread:`,
`setGlobal:`, ...). Present on iOS 16 and therefore fine: `CABackdropLayer`, `CAFilter`, `CAPortalLayer`,
`CAMatchMoveAnimation`, `CAMatchPropertyAnimation`, `CAPresentationModifier(Group)`, `CAHostingLayer` strings, and
CoreMaterial (all 22 imports resolve).

HDR/EDR on the iPhone X (SDR panel): constants plus no-op category methods, headroom functions return 1.0.
Difficulty Easy.

### 4.4 Liquid Glass (Solarium)

- SwiftUICore decides in `SwiftUI.Solarium.enablement(_:) -> {disabled, compatibility, enabled}` using three criteria
  (feature flag, linked-on SDK check via `_dyld_program_sdk_at_least`, hardware support). Disassembly of
  `hardwareSupportsSolarium` (0x1884095ec) shows **there is no real hardware check**:
  `hardwareSupports = IgnoreSolariumHardwareCheck || !FailSolariumHardwareCheck`, both read from user defaults
  (`com.apple.SwiftUI.FailSolariumHardwareCheck`, `...IgnoreSolariumHardwareCheck`, `...IgnoreSolariumLinkedOnCheck`,
  `...IgnoreSolariumOptOut`). `enabled` requires the criteria bitmask to contain feature flag and hardware support
  (inferred from the `mask & ~2 == 5` compare in `computeValues`; confirm on device). The Info.plist key
  `UIDesignRequiresCompatibility` is the official opt-out (compatibility level).
- Because the project reports truthful `#available`/sysctl versions and only runs apps whose minimum iOS is at most 18,
  any explicit `.glassEffect` call is behind an `if #available(iOS 26, *)` that stays false. What remains is SwiftUI's
  automatic adoption by linked-on SDK, which the two switches above turn off.
- Real glass cannot degrade "gracefully" by itself: it needs `CASDFLayer`/`CASDFElementLayer` contents and the glass
  filters (`glassBackground`, `glassForeground`, displacement, refraction) which are implemented in the render server
  (`CA::Render::SDFLayer`, `GlassForegroundFilter`; Encore `glass_parity_report.md` 2.1/2.2). iOS 16's backboardd
  does not know them. Classes must exist as inert stubs so dyld and Swift unwrap succeed.
- DesignLibrary 27 is the Swift module that holds `GlassMaterialProvider` (98 SwiftUICore imports, all missing
  because the library is new). It links SwiftUICore, QuartzCore, Metal, libswiftXPC and `Gestures`; its Siri-wave
  Metal 4 code (60 Metal 4 selectors) and `MuranoXPCClient` (`com.apple.muranod`) are not reached when Solarium is
  disabled. `Gestures` (91 SwiftUI imports) is in the same situation. Port both with the family.
- Fallback to blur: materials (`.regularMaterial` etc.) already use CoreMaterial + `CABackdropLayer` + gaussian blur,
  which iOS 16 supports. A `UIVisualEffectView`-style replacement for `.glassEffect` is optional (Hard, not needed
  unless an app unconditionally calls it).

## 5. Work list

Difficulty: E under half a day, M 1-3 days, H 1-3 weeks, VH research or maybe infeasible. Counts are symbols unless noted.
Machine-readable copy: `build/modern/rendering/worklist.tsv`.

### 5.1 RenderBox 27 port

| Item | Count | Difficulty |
|---|---|---|
| Relink RenderBox 27 as standalone arm64 dylib, new install name, redirect SwiftUI/SwiftUICore/Symbols/DesignLibrary binds; PAC stripping; 108 LDAPR to LDAR | 1 | M |
| Set `RB_DISABLE_GPU=1` before RenderBox initialises (compat constructor) | 1 | E |
| Keep RB16 from loading beside RB27 (Charts/CoreChartSwift, ChronoKit, ComplicationDisplay) | 1 | M |
| `malloc_type_{malloc,calloc,realloc,free}`, typed `operator new/delete` x4 | 8 | E |
| `vImageSepConvolve_ARGB8888` via `vImageSepConvolve_Planar8` per channel | 1 | E |
| CoreGraphics headroom functions (SDR stubs with side table) | 8 | E |
| `CGColorSpaceGetID/CreateWithID/CopyFromIOSurface`, `CGPathIsPrimitive` | 4 | M |
| `kCGImage*`, `kIOSurfaceContentHeadroom` constants | 4 | E |
| QuartzCore: 70 `kCAFilter*` names + 3 `CAToneMapMode*` constants | 73 | E |
| `CADisplayLink displayLinkWithSystemIdentifier:...`, `CALayer setContentsMaximumDesiredEDR:/setToneMapMode:` categories | 3 | E |
| On-device probe of RBDrawingState/CGContext, RBNullDevice, RBLayer on CPU (adapt Encore `rbsdfprobe`) | 1 | M |

### 5.2 QuartzCore additions for SwiftUI

| Item | Count | Difficulty |
|---|---|---|
| `CADynamicRange*` constants, `CALayer` preferredDynamicRange/EDR/CDR category | 3 + 4 | E |
| `kCAFilter*` (7 SwiftUI-only) + guard so `CAFilter filterWithType:` returns nil for the new types | 7 | E |
| `kCALayerCornerRadiusAutomaticPill` sentinel to min(w,h)/2 | 1 | M |
| CASDF stubs: 10 classes, 4 constants, about 40 setters | 14 | E-M |
| `flushWithTransactionAndTargetTime:`, `setAllowsFilteredLuma:` | 2 | E |

### 5.3 CoreUI, symbols

| Item | Count | Difficulty |
|---|---|---|
| CUICatalog lookup shims (5 selectors) | 5 | M |
| `CUIVectorGlyphLayer` stub + 12 constants | 13 | M |
| Phase 2: relink CoreUI 27 with renamed ObjC classes (165 classes, 2.2 MB) | 1 | H |
| iOS 27 CoreGlyphs.bundle data (needs iOS 27 rootfs) | 1 | M |
| SFSymbols 27, Symbols 27 relink | 2 | E-M |

### 5.4 Glass and design

| Item | Count | Difficulty |
|---|---|---|
| Register `com.apple.SwiftUI.FailSolariumHardwareCheck=YES` before SwiftUI starts; add `UIDesignRequiresCompatibility=YES` to rewritten Info.plist; assert `Solarium.enablement != .enabled` | 1 | E |
| Port DesignLibrary 27 and Gestures 27 (Swift libraries) | 2 | M |
| Optional `.glassEffect` to blur mapping | 1 | H |

### 5.5 CoreText (text, 47)

| Item | Count | Difficulty |
|---|---|---|
| Swift overlay (`LineHeight`, `Alignment`, `AdaptiveImageGlyph`) + `CTAdaptiveImageGlyph` | 31 | M |
| 8 run/line accessors and constants | 8 | E-M |
| attribute-override draw, line decorations, clipping metrics, language lookup | 8 | H |

### 5.6 GPU path (not chosen)

| Item | Difficulty |
|---|---|
| AIR compatible with iOS 16 compiler for RenderBox's shaders (downgrader or harvested A11 archives) | VH |
| SwiftUI `Shader`/`ShaderLibrary` with app metallibs | VH (feature off) |

## 6. Open points and verification plan

Needs device (none run here):
1. Probe: load RenderBox 27 relink in an iOS 16 app, set `RB_DISABLE_GPU=1`, draw through `RBDrawingStateFromCGContext`,
   `-[RBNullDevice renderImageInRect:options:renderer:]`, and show an `RBLayer`. Confirms the CPU path and that iOS 16's
   `CALayer` accepts `CARenderValue` contents.
2. Print `Solarium.enablement(.iOS)` with the defaults set. Confirms the switch.
3. One call `newLibraryWithData:` of RenderBox 27's `default.metallib` on iOS 16 to record the exact Metal error
   (needs the file from the iOS 27 rootfs).
4. Check the 4 FRINT32/64 candidates and decide how the relinker treats the LDAPR sites.

Not established offline: the metallib's AIR version, what exactly each of the 70 `kCAFilter*` strings contains (the
convention `inputXxx` is expected; values can be read from QuartzCore 27's `__DATA` once the dumps are made loadable),
and whether CoreUI 16 can read every vector-glyph rendition that actool 27 produces.

## 7. Reproduction

All scripts take no arguments except where noted and write to `build/modern/rendering/`. Extracted Apple binaries are
in `build/modern/rendering/dumps/` (about 38 MB) and are not to be committed.

| Script (`scripts/modern/rendering/`) | Output |
|---|---|
| `rb_compare.py` | exports, classes, 68 missing, RenderBox 27 imports (`rb_*.txt`, `rb27_imports.json`) |
| `rb_objc_diff.py` | `rb_objc_diff.txt` |
| `rb_selector_gap.py` | `rb_selector_gap.txt` |
| `swiftui_imports.py` | `swiftui_missing_*.txt`, `swiftui_missing_by_provider.json` |
| `swiftui_selector_gap.py` | `swiftui_selector_gap.txt` |
| `isa_scan.py <macho>...` | `isa_scan.txt` |
| `make_worklist.py` | `worklist.tsv`, `qc_missing_union.json` |

Dumps were produced with `ipsw dyld extract <DSC> <path> -o dumps/<name>`, `ipsw class-dump`, and
`ipsw dyld objc sel -i <image>` (class dumps and selector lists in `dumps/`).
