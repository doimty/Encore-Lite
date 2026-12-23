#!/usr/bin/env python3
"""Build build/modern/rendering/worklist.tsv from the analysis outputs (run rb_compare.py and swiftui_imports.py first).
Columns: area, item, count, kind, strategy, difficulty (E<0.5d, M 1-3d, H 1-3w, VH research / maybe infeasible)."""
import json, re, collections
from pathlib import Path
O = str(Path(__file__).resolve().parents[3]) + '/build/modern/rendering'
rb = json.load(open(O + '/rb27_imports.json'))
sw = json.load(open(O + '/rb_swiftui_imports.json'))
miss68 = sorted(sw['missing'])

def rows_of(name):
    return [l.rstrip('\n').split('\t') for l in open('%s/swiftui_missing_%s.txt' % (O, name))]
qc_sw = [r[0] for r in rows_of('QuartzCore')]
qc_rb = rb['QuartzCore']['missing_vs_ios16_export']
qc_union = sorted(set(qc_sw) | set(qc_rb))

W = []
def add(*a): W.append(a)

# --- 68 RenderBox entry points: what they are (grouped), all supplied by porting RenderBox 27
grp = collections.OrderedDict([
    ('SF Symbol effects (RBSymbolAnimator class + RBSymbolAnimation*/RBSymbolUpdate* functions)', lambda s: 'RBSymbol' in s),
    ('Render-thread animation (RBAnimation, Schedule/CancelAnimationHandler, InterpolatorAnimation, AddAnimationStyle)', lambda s: s in ('_OBJC_CLASS_$_RBAnimation', '_RBCancelAnimationHandler', '_RBScheduleAnimationHandler', '_RBDisplayListInterpolatorAnimation', '_RBDrawingStateAddAnimationStyle')),
    ('Metal shader effects (RBShader, RBShaderLibrary, AddShaderFilter[Layer])', lambda s: 'Shader' in s),
    ('Variable blur (AddVariableBlurFilter/Layer)', lambda s: 'VariableBlur' in s),
    ('Glass/SDF + CAFilter + curves (AddDistanceFilter2, AddCAFilter, AddRGBACurvesFilter)', lambda s: s in ('_RBDrawingStateAddDistanceFilter2', '_RBDrawingStateAddCAFilter', '_RBDrawingStateAddRGBACurvesFilter')),
    ('New styles (Rotation, Rotation3D, AffineTransform, PathProjection, Placeholder, AddStyle, ShadowStyle3, SetAttribute)', lambda s: re.search(r'AddRotation|AddAffine|AddPathProj|AddPlaceholder|AddStyle$|AddShadowStyle3|SetAttribute', s) is not None),
    ('Draw/clip variants (ClipShape2, DrawDisplayList2, DrawLayerByReference, DrawPlaceholder)', lambda s: re.search(r'ClipShape2|DrawDisplayList2|DrawLayerByRef|DrawPlaceholder', s) is not None),
    ('Display-list archiving (RBEncoderSet, RBDecoderCreateCGFontWithData)', lambda s: s in ('_OBJC_CLASS_$_RBEncoderSet', '_RBDecoderCreateCGFontWithData')),
    ('Color/HDR/path utilities (RBColorMakeGradient, RBColorNull, RBImageRendererTargetHeadroom, RBPathApplyLines, RBPathStorageGetCGPath)', lambda s: s in ('_RBColorMakeGradient', '_RBColorNull', '_RBImageRendererTargetHeadroom', '_RBPathApplyLines', '_RBPathStorageGetCGPath')),
])
left = set(miss68); counts = collections.OrderedDict()
for g, f in grp.items():
    m = [s for s in miss68 if f(s) and s in left]
    counts[g] = len(m); left -= set(m)
for g, c in counts.items():
    add('RenderBox 27 (provided by the port)', g, c, 'symbol', 'comes with RenderBox 27; cannot be rebuilt on RB16', 'n/a')
if left:
    add('RenderBox 27 (provided by the port)', 'ungrouped: ' + ','.join(sorted(left)), len(left), 'symbol', 'comes with RenderBox 27', 'n/a')

# --- port RB27
add('RenderBox 27 port', 'relink RB27 (2.8 MB, 376k instruction words) as standalone arm64 dylib, new install name, redirect SwiftUI-family binds', 1, 'port', 'same pipeline as SwiftUICore; strip PAC (6400 sp-form + 3673 retab + 493 braa/blraa), rewrite 108 LDAPR(B/H) -> LDAR (A11 is v8.2)', 'M')
add('RenderBox 27 port', 'configure CPU renderer: setenv RB_DISABLE_GPU=1 before RenderBox initialises (RBDevice isSupported=NO; SwiftUI falls back to RBNullDevice)', 1, 'config', 'constructor in the compat dylib; also RB_USE_BINARY_ARCHIVE=0 not needed on CPU path', 'E')
add('RenderBox 27 port', 'keep RB16 and RB27 from co-loading (RB16 importers: SwiftUI16, CoreChartSwift, ChronoKit, ComplicationDisplay; duplicate RB* class names)', 1, 'risk', 'rewrite tool must also redirect Charts/CoreChartSwift to RB27 or forbid loading the iOS16 copy', 'M')
add('RenderBox 27 port', 'on-device probe: RBDrawingStateFromCGContext draw, RBNullDevice renderImageInRect, RBLayer display with RB_DISABLE_GPU (adapt Encore rbsdfprobe)', 1, 'verify', 'no phone access in this task', 'M')

# --- missing imports of RB27 (outside RenderBox)
def miss(p): return rb[p]['missing_vs_ios16_export']
add('RB27 imports missing on iOS 16', 'libSystem malloc_type_{malloc,calloc,realloc,free}', 4, 'function', 'forward to malloc/calloc/realloc/free (typed-malloc hint ignored)', 'E')
add('RB27 imports missing on iOS 16', 'libc++ typed operator new/new[]/delete/delete[] (__type_descriptor_t overloads)', 4, 'function', 'forward to untyped operator new/delete', 'E')
add('RB27 imports missing on iOS 16', 'Accelerate vImageSepConvolve_ARGB8888', 1, 'function', 'implement through vImageSepConvolve_Planar8 per channel (de-interleave) or two vImageConvolve passes', 'E')
cg = miss('CoreGraphics')
add('RB27 imports missing on iOS 16', 'CoreGraphics EDR/headroom: ' + ', '.join(s for s in cg if 'Headroom' in s), len([s for s in cg if 'Headroom' in s]), 'function', 'SDR stubs: headroom=1.0, setters keep value in a side table keyed by object', 'E')
add('RB27 imports missing on iOS 16', 'CoreGraphics CGColorSpaceGetID/CreateWithID/CopyFromIOSurface', 3, 'function', 'ID registry in a side table (hash of ICC/name); IOSurface variant reads kIOSurfaceColorSpace property', 'M')
add('RB27 imports missing on iOS 16', 'CoreGraphics CGPathIsPrimitive', 1, 'function', 'return false (RB then takes generic path route)', 'E')
add('RB27 imports missing on iOS 16', 'CFString constants kCGImageCompressedSurfaceRequest, kCGImageProviderBitmapInfo, kCGImageProviderContentHeadroom, kIOSurfaceContentHeadroom', 4, 'constant', 'define strings (values readable from the iOS 27 CoreGraphics/IOSurface dumps)', 'E')
add('RB27 imports missing on iOS 16', 'QuartzCore kCAFilter* parameter names + CAToneMapMode{Automatic,IfSupported,Never}', len([s for s in qc_rb if s.startswith('_kCAFilter')]) + len([s for s in qc_rb if 'ToneMap' in s]), 'constant', 'NSString constants; values follow the inputXxx naming of the existing iOS 16 kCAFilterInput* strings; iOS 16 render server ignores unknown inputs', 'E')

# --- QuartzCore for SwiftUI family
add('QuartzCore additions (SwiftUI family)', 'CADynamicRange{Standard,ConstrainedHigh,High} constants', 3, 'constant', 'NSString constants; CALayer -setPreferredDynamicRange:, contentsEDRStrength/CDRStrength, setContentsMaximumDesiredEDR:, setToneMapMode: as category no-ops with associated-object storage (A11 panel is SDR)', 'E')
add('QuartzCore additions (SwiftUI family)', 'kCAFilter{ChromaticAberrationMap,DisplacementMap,EDRGainMultiply,InputAllowsGroup,InputBackdropAware,InputSourceSublayerName,PlusDIgnoreAlpha}', 7, 'constant', 'constants; guard +[CAFilter filterWithType:] returning nil for these types (iOS 16 render server has no such filters)', 'E')
add('QuartzCore additions (SwiftUI family)', 'kCALayerCornerRadiusAutomaticPill', 1, 'constant', 'sentinel; translate to min(w,h)/2 in a -layoutSublayers/-setCornerRadius: hook', 'M')
add('QuartzCore additions (SwiftUI family)', 'CASDFLayer, CASDFElementLayer + 8 CASDF*Effect classes + kCASDFElementLayer{ModeBounds,ModeContents,OperationSubtraction,OperationUnion} + ~45 setters', 10, 'class', 'inert stubs (CALayer/NSObject subclasses that accept and ignore setters) so dyld binds and Swift unwraps succeed; real SDF/glass is a backboardd (render server) feature absent on iOS 16', 'E-M (stub) / impossible (real)')
add('QuartzCore additions (SwiftUI family)', 'CADisplayLink +displayLinkWithSystemIdentifier:target:selector:, CAPresentationModifierGroup -flushWithTransactionAndTargetTime:, CABackdropLayer -setAllowsFilteredLuma:', 3, 'selector', 'forward to displayLinkWithTarget:selector: / flushWithTransaction / no-op', 'E')

# --- CoreUI / symbols
add('CoreUI vector glyph / SF Symbols', 'CUICatalog lookups: namedVectorGlyph...(continuous|discrete + locale), imageWithName:...locale:, namedVectorImageWithName:...locale: (5 selectors)', 5, 'selector', 'phase 1 category on CUICatalog forwarding to the iOS 16 signatures (drop locale); continuous weight/size -> nearest discrete glyphWeight/glyphSize', 'M')
add('CoreUI vector glyph / SF Symbols', 'CUIVectorGlyphLayer (+Hierarchical/Multicolor), _CUIVectorGlyphContinuous{Size x3, Weight x9} constants, CUINamedVectorGlyph layer/metric accessors (~33 selectors RB27 sends)', 13, 'class+constants', 'phase 1: stub class + constants so binds resolve; symbol effects/layer drawing disabled', 'M')
add('CoreUI vector glyph / SF Symbols', 'phase 2: relink CoreUI 27 (165 classes, 2.2 MB, in-process, no xpc) with renamed ObjC classes to coexist with CoreUI 16 used by UIKit 16', 1, 'port', 'class-name rewrite in __objc_classlist/ro names + all string refs; CoreUI16 stays for UIKit; needs 2 CGSVG + 1 CGPath + vDSP-class imports (vDSP are false positives)', 'H')
add('CoreUI vector glyph / SF Symbols', 'iOS 27 CoreGlyphs.bundle data (new SF Symbols) - not in the dyld cache; needs the iOS 27 rootfs', 1, 'data', 'extract from an IPSW system volume (not available offline here)', 'M')
add('CoreUI vector glyph / SF Symbols', 'SFSymbols 27 (1.9 MB Swift lib; 4 missing getters symbol_order/nofill_to_fill/private_*)', 1, 'port', 'relink like the other family members; no daemon', 'E-M')
add('CoreUI vector glyph / SF Symbols', 'Symbols 27 (public NSSymbolEffect API): needs 12 RenderBox symbols only', 1, 'port', 'resolved once RenderBox 27 is ported', 'E')

# --- Glass
add('Liquid Glass', 'disable Solarium: register NSUserDefaults com.apple.SwiftUI.FailSolariumHardwareCheck=YES before first SwiftUI use (hardwareSupportsSolarium = Ignore || !Fail, verified by disassembly) and add UIDesignRequiresCompatibility=YES to rewritten Info.plist', 1, 'config', 'compat dylib constructor + rewrite_app Info.plist edit', 'E')
add('Liquid Glass', 'port DesignLibrary 27 (98 SwiftUICore imports: GlassMaterialProvider, CABackgroundExtensionView, DesignIdiom...)', 1, 'port', 'Swift dylib on top of SwiftUICore; its Siri-wave Metal4 and Murano XPC code is never reached with Solarium disabled', 'M')
add('Liquid Glass', 'port Gestures 27 (91 imports) - same family', 1, 'port', 'in-process private framework', 'M')
add('Liquid Glass', 'optional: map GlassMaterialProvider-using paths to CoreMaterial blur (CABackdropLayer + gaussianBlur, all 22 CoreMaterial imports exist on iOS 16)', 1, 'optional', 'only if some app calls .glassEffect behind a runtime check that stays true; #available(iOS 26) is false so unlikely', 'H')

# --- CoreText
ct = rows_of('CoreText')
add('CoreText (text rendering, 47 symbols)', 'AttributeScopes.CoreTextAttributes Swift overlay (LineHeight, Alignment, AdaptiveImageGlyph) + CTAdaptiveImageGlyph', len([r for r in ct if r[0].startswith('_$s')]) + 1, 'swift overlay', 'relink/compile overlay; NSAdaptiveImageGlyph also missing from UIFoundation (5 symbols)', 'M')
add('CoreText (text rendering, 47 symbols)', 'CTLineGetRunCount/GetRunAtIndex/GetRangeOfCharacterClusterAtIndex, CTFontDescriptorGetContentSizeCategoryFromIndex, CTLineHeightToNSParagraphStyleBaselineInterval[Type], kCTFont{LineSpacingOverride,TargetEnvironment}Attribute', 8, 'function', 'wrappers over CTLineGetGlyphRuns / CTLineGetStringRange; constants', 'E-M')
add('CoreText (text rendering, 47 symbols)', 'CTRunDrawWithAttributeOverrides, CTLineCreateCopyWithAttributeOverrides, CTLineDecoration{ApplyWithBlock,GetFragment,GetSegment,GetSegmentColor}, CTFontGetClippingMetrics, CTFontCopyTallestTextStyleLanguageForString', 8, 'function', 'reimplement decoration geometry (underline/strike) and attribute-override draw on top of CTRunDraw; clipping metrics from font bounding boxes', 'H')

# --- GPU path
add('GPU path for RB27 on A11 (not chosen)', 'RB27 default.metallib/archive.metallib (AIR, language version above Metal 3.0) must compile on iOS 16 MTLCompilerService; iOS 16 Metal rejects "language version incompatible with this OS"', 1, 'blocker', 'needs AIR downgrader, or A11 binary archives harvested on an Encore phone with RB_SAVE_ARCHIVES and accepted by the iOS 16 driver (compiler hash check)', 'VH')
add('GPU path for RB27 on A11 (not chosen)', 'Apple4 limits RB27 already handles: RB_FUNCTION_POINTERS=0 (stitched fns via privateFunctions), no extended ICB, no residency sets, no sparse heaps, no lossless compressed surfaces', 1, 'info', 'see report section 4', 'n/a')

with open(O + '/worklist.tsv', 'w') as f:
    f.write('area\titem\tcount\tkind\tstrategy\tdifficulty\n')
    for r in W:
        f.write('\t'.join(str(x) for x in r) + '\n')
print(len(W), 'rows; QuartzCore missing union (SwiftUI family + RB27):', len(qc_union), ' SwiftUI-only', len(qc_sw), ' RB27-only', len(qc_rb))
json.dump({'qc_union': qc_union, 'qc_swiftui': qc_sw, 'qc_rb27': qc_rb, 'rb68_groups': counts}, open(O + '/qc_missing_union.json', 'w'), indent=1)
print(json.dumps(counts, indent=1))
