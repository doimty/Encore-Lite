# Graphics / text / system seam for the EncoreModern SwiftUI family

Scope: every provider of the relinked iOS 27 images except UIKit, Foundation and libswift*. Source of truth for what is
missing: `build/modern/stage/missing.json` (re-read after each lead build). Values and semantics below were read from the
iOS 27 implementation (24B156 cache, `ipsw dyld disass`, cfstring/double reads) or the macOS 27 SDK headers and
.swiftinterface files. Nothing here was run on a phone.

## Files

| File | Provider(s) | Content |
|---|---|---|
| `shims/modern/graphics/QuartzCoreModern.m` | QuartzCore | 85 string constants (`kCAFilter*`, `CAToneMapMode*`, `CADynamicRange*`, `kCASDFElementLayer*`), `kCALayerCornerRadiusAutomaticPill` (NaN sentinel `0x7FFC000000000000`), 11 `CASDF*` classes (inert property holders generated from the iOS 27 class dump), CALayer/CABackdropLayer/CADisplayLink/CAPresentationModifierGroup additions, `CAMetalDisplayLink` |
| `shims/modern/graphics/CoreGraphicsModern.c` | CoreGraphics, IOSurface, Accelerate, libSystem | headroom/EDR queries (SDR answers), color space IDs, `CGColorSpaceCopyFromIOSurface`, `CGPathIsPrimitive`, `CGPathCreateWithContinuousRoundedRect`, `vImageSepConvolve_ARGB8888`, `os_eligibility_get_domain_answer`, 4 constants |
| `shims/modern/graphics/CoreTextModern.m` | CoreText, UIFoundation, CoreFoundation | CTLine/CTRun/CTFont additions, `CTAdaptiveImageGlyph`, `NSAdaptiveImageGlyph`, text constants, `CFAttributedStringGetStatisticalWritingDirections` |
| `shims/modern/graphics/CoreUIModern.m` | CoreUI | continuous glyph size/weight constants, `CUIVectorGlyphLayer`, CUICatalog lookups and CUINamedVectorGlyph layer accessors forwarding to iOS 16 CoreUI |
| `shims/modern/graphics/DataDetectionModern.m` | DataDetection | swiftcall getter for `Match.originalResult` |
| `shims/modern/graphics/MiscModern.m` | AXCoreUtilities, AutoFillCore, CMCapture, CoreMedia, PassKitCore, SafariShared, UIKitServices, UserActivity, Accessibility, Metal, WebKit | string constants, `AXAssistiveAccessEnabled`, `UISSystemReferenceAngleForContextID`, inert MTL4*/residency/WKWebExtension classes |
| `shims/modern/swift/CoreText/` | CoreText (module) | `AttributedString.LineHeight/TextAlignment/AdaptiveImageGlyph`, `AttributeScopes.CoreTextAttributes` |
| `shims/modern/swift/CoreGraphics/` | CoreGraphics (module) | `Region` (frozen layout, `init(rects:)`, `init(_:)`, `apply`, Collection, Equatable, Codable), `CGPathFillRule`, CGContext/CGPath helpers, CGPoint/CGSize/CGRect/CGAffineTransform/CGVector conformances |
| `shims/modern/swift/DataDetection/` | DataDetection (module) | `DataDetector`, `Match`, `SemanticDetails`, `StringProtocol.dataDetectorMatches` over NSDataDetector |
| `shims/modern/swift/SFSymbols/` | SFSymbols (module) | `symbol_order`, `private_symbol_order`, `nofill_to_fill`, `private_nofill_to_fill` (generated from the iOS 27 data) |
| `shims/modern/swift/Accessibility/` | Accessibility (module) | `AccessibilityNotification.Announcement` |
| `shims/modern/swift/{CommunicationsUI,MusicKit,PhotosIntelligence,IntelligenceFlowProto,IntelligenceFlow,GeoServices,IntelligencePlatform,FoundationModels,GenerativeModels,JetEngine}/` | frameworks absent on iOS 16 | placeholder types with the exact descriptor symbols SwiftUI 27 references |

## Build requirements

1. `scripts/build_modern_compat.py` must compile `shims/modern/swift/CoreGraphics` with `-Xfrontend -import-underlying-module`
   (the module is named CoreGraphics, so the C module of the same name is otherwise not imported: `CGMutablePath`,
   `CGContext`, `CGPath` are unknown). All other Swift module directories compile with the existing flags.
2. `shims/modern/uikit/Controls_AdaptiveGlyph.m` defines `NSAdaptiveImageGlyph` as well; this seam implements it for real
   (backed by `CTAdaptiveImageGlyph`, HEIC content type as iOS 27) in `CoreTextModern.m`. Drop one of the two.
3. `shims/mobile/CoreGraphicsOverlay.swift` already provides `CGMutablePath.move/addLine/addCurve`, `CGColor.components`
   and `CGContext.draw(_:in:byTiling:)` under the iOS 27 symbol names, so they are deliberately not repeated; the `CGPathFillRule`
   aliases in `shims/mobile/aliases.txt` are skipped by the aliases step because this module defines the enum itself.

## Semantics worth knowing

* HDR/EDR: iPhone X is SDR. Content headroom answers 0.0 ("unknown", same as an ordinary iOS 27 CGColor/CGImage), the EDR
  target headroom of a context 1.0, `CGImageCopyHeadroomFromOriginal` false. `CALayer` HDR properties are stored and ignored.
* CASDF*: no render-server support on iOS 16, so these are property holders; SwiftUI keeps Solarium disabled
  (`ModernImages.c`). `kCALayerCornerRadiusAutomaticPill` is honored (min(w,h)/2, follows bounds) by swizzling
  `-[CALayer setCornerRadius:]` / `-setBounds:`; the bounds hook costs one atomic load unless a pill layer exists.
* CoreText: `CTLineDecorationApplyWithBlock` enumerates nothing (CoreText 16 draws underline/strikethrough itself),
  `CTRunDrawWithAttributeOverrides` draws the plain run, `CTLineCreateCopyWithAttributeOverrides` returns the line unchanged,
  `CTLineGetRangeOfCharacterClusterAtIndex` derives the cluster from the glyph-to-string maps,
  `CTFontCopyTallestTextStyleLanguageForString` uses a script table (th, lo, km, my, Indic scripts, bo, ar).
* `AttributedString.LineHeight` is a 9-byte value (CGFloat + tag 0 multiple, 1 leading, 2 exact, 3 variable); `normal` is
  multiple(1.2), `tight` 1.0, `loose` 1.5. `CTLineHeightToNSParagraphStyleBaselineInterval[Type]` read that layout.
* CoreUI "phase 1": iOS 16 CoreUI stays. New lookups drop `locale:` and map continuous size/weight to the nearest discrete
  glyph size (1-3) and weight (1-9); layer accessors return one layer holding the whole glyph path, so static symbols draw and
  symbol effects have nothing to animate.
* `Region`: layout read from CoreGraphics 27 (`extent` = x lower, x upper, y lower, y upper, NaN when empty; `spanMinYs` =
  band boundaries plus the closing y; `spanEnds` = cumulative end index into `allSegments` per band, the closing band
  empty; `allSegments` = merged x ranges per band; a single rectangle keeps only the extent; equal neighbouring bands merge).
  `Region.init(rects:)` was verified against the real iOS 27 implementation on macOS 27 (silgen call into the host
  CoreGraphics, `__owned` argument convention) on about 700k random rectangle sets including empty, negative, NaN and infinite
  rectangles: 0 differences. Collection element is `(x: Range<CGFloat>, y: Range<CGFloat>)` as in iOS 27; its order, `apply`
  for rotations (bounding boxes) and the Codable format were not verifiable.
* DataDetection: matches come from `NSDataDetector` (link, e-mail, phone, address, date); the other iOS 27 kinds produce no
  match; `originalResult` is nil.

## Not provided

* `__dyld_lazy_load` (libSystem): the dyld 27 lazy-load binder; the relinker has to turn lazy-load imports into ordinary binds.
* SafariShared `addressBookFieldLabelPatternMatchers2`, `creditCardCardholderFieldLabels`: raw data tables of unknown size.
* CoreUI 27 relink (phase 2), `CGSVGDocumentSetPreferredColorSpace`, `CGSVGShapeNodeCreateCGPath`.
* Real Metal 4 / MTLResidencySet / glass rendering, `CTLineDecoration` enumeration, per-glyph attribute overrides.
