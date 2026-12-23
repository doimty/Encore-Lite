// QuartzCore 27 additions for the EncoreModern SwiftUI family on iOS 16 (graphics seam).
//
// What iOS 16 QuartzCore lacks and SwiftUICore/RenderBox/DesignLibrary 27 import or send:
//  * string constants: CADynamicRange*, CAToneMapMode*, kCAFilter* names, kCASDFElementLayer*
//    (values read from the iOS 27 QuartzCore __DATA_CONST cfstrings, byte-exact),
//    kCALayerCornerRadiusAutomaticPill (a NaN sentinel, 0x7FFC000000000000, as in iOS 27)
//  * CASDF*: Liquid Glass SDF layer and effect classes. The render server of iOS 16 (backboardd)
//    cannot draw them, so these are inert property holders: they exist so dyld binds and
//    Swift/ObjC code can configure them (SwiftUI keeps Solarium disabled, see ModernImages.c).
//  * selectors new on CALayer / CABackdropLayer / CADisplayLink / CAPresentationModifierGroup:
//    added at load time only where iOS 16 has no implementation; HDR/EDR state is stored and
//    otherwise ignored (the iPhone X panel is SDR, headroom is always 1.0).
#import <Foundation/Foundation.h>
#import <QuartzCore/QuartzCore.h>
#import <CoreGraphics/CoreGraphics.h>
#import <objc/runtime.h>
#import <math.h>

#pragma clang diagnostic ignored "-Wobjc-missing-super-calls"
#pragma clang diagnostic ignored "-Wincomplete-implementation"
#pragma clang diagnostic ignored "-Wduplicate-decl-specifier"
#pragma clang diagnostic ignored "-Wavailability"
#pragma clang diagnostic ignored "-Wunguarded-availability-new"
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"

#define ENCORE_EXPORT __attribute__((visibility("default"), used))

// ---------------------------------------------------------------------------------------------
// Constants
// ---------------------------------------------------------------------------------------------
NSString *const CADynamicRangeAutomatic = @"automatic";
NSString *const CADynamicRangeConstrainedHigh = @"constrainedHigh";
NSString *const CADynamicRangeHigh = @"high";
NSString *const CADynamicRangeStandard = @"standard";
NSString *const CAToneMapModeAutomatic = @"automatic";
NSString *const CAToneMapModeIfSupported = @"ifSupported";
NSString *const CAToneMapModeNever = @"never";
NSString *const kCAFilterChromaticAberrationMap = @"chromaticAberrationMap";
NSString *const kCAFilterDisplacementMap = @"displacementMap";
NSString *const kCAFilterEDRGainMultiply = @"edrGainMultiply";
NSString *const kCAFilterGlassBackground = @"glassBackground";
NSString *const kCAFilterGlassForeground = @"glassForeground";
NSString *const kCAFilterInputAberrationAmount = @"inputAberrationAmount";
NSString *const kCAFilterInputAberrationAngle = @"inputAberrationAngle";
NSString *const kCAFilterInputAberrationHeight = @"inputAberrationHeight";
NSString *const kCAFilterInputAberrationOffset = @"inputAberrationOffset";
NSString *const kCAFilterInputAllowsGroup = @"inputAllowsGroup";
NSString *const kCAFilterInputBackdropAware = @"inputBackdropAware";
NSString *const kCAFilterInputBleedAmount = @"inputBleedAmount";
NSString *const kCAFilterInputBleedBlurRadius = @"inputBleedBlurRadius";
NSString *const kCAFilterInputBleedColorMatrixBlack = @"inputBleedColorMatrixBlack";
NSString *const kCAFilterInputBleedColorMatrixFillColor = @"inputBleedColorMatrixFillColor";
NSString *const kCAFilterInputBleedColorMatrixSaturation = @"inputBleedColorMatrixSaturation";
NSString *const kCAFilterInputBleedColorMatrixWhite = @"inputBleedColorMatrixWhite";
NSString *const kCAFilterInputBleedDarkenBlend = @"inputBleedDarkenBlend";
NSString *const kCAFilterInputBleedDistance0 = @"inputBleedDistance0";
NSString *const kCAFilterInputBleedDistance1 = @"inputBleedDistance1";
NSString *const kCAFilterInputBleedHeight = @"inputBleedHeight";
NSString *const kCAFilterInputBleedOpacity = @"inputBleedOpacity";
NSString *const kCAFilterInputBlurDistance0 = @"inputBlurDistance0";
NSString *const kCAFilterInputBlurDistance1 = @"inputBlurDistance1";
NSString *const kCAFilterInputBlurDistance2 = @"inputBlurDistance2";
NSString *const kCAFilterInputBlurDistance3 = @"inputBlurDistance3";
NSString *const kCAFilterInputBlurOpacity0 = @"inputBlurOpacity0";
NSString *const kCAFilterInputBlurOpacity1 = @"inputBlurOpacity1";
NSString *const kCAFilterInputBlurOpacity2 = @"inputBlurOpacity2";
NSString *const kCAFilterInputBlurOpacity3 = @"inputBlurOpacity3";
NSString *const kCAFilterInputBlurRadius = @"inputBlurRadius";
NSString *const kCAFilterInputClamp = @"inputClamp";
NSString *const kCAFilterInputClampPreserveHue = @"inputClampPreserveHue";
NSString *const kCAFilterInputEdgeEnd = @"inputEdgeEnd";
NSString *const kCAFilterInputEdgeOpacityEnd = @"inputEdgeOpacityEnd";
NSString *const kCAFilterInputEdgeOpacityStart = @"inputEdgeOpacityStart";
NSString *const kCAFilterInputEdgeStart = @"inputEdgeStart";
NSString *const kCAFilterInputFaceColorMatrixBlack = @"inputFaceColorMatrixBlack";
NSString *const kCAFilterInputFaceColorMatrixFillColor = @"inputFaceColorMatrixFillColor";
NSString *const kCAFilterInputFaceColorMatrixSaturation = @"inputFaceColorMatrixSaturation";
NSString *const kCAFilterInputFaceColorMatrixWhite = @"inputFaceColorMatrixWhite";
NSString *const kCAFilterInputFaceOpacity = @"inputFaceOpacity";
NSString *const kCAFilterInputFade = @"inputFade";
NSString *const kCAFilterInputInnerRefractionAmount = @"inputInnerRefractionAmount";
NSString *const kCAFilterInputInnerRefractionHeight = @"inputInnerRefractionHeight";
NSString *const kCAFilterInputMaskImage = @"inputMaskImage";
NSString *const kCAFilterInputMaxHeadroom = @"inputMaxHeadroom";
NSString *const kCAFilterInputOffset = @"inputOffset";
NSString *const kCAFilterInputOuterRefractionAmount = @"inputOuterRefractionAmount";
NSString *const kCAFilterInputOuterRefractionHeight = @"inputOuterRefractionHeight";
NSString *const kCAFilterInputRefractionAmount = @"inputRefractionAmount";
NSString *const kCAFilterInputRefractionDistance0 = @"inputRefractionDistance0";
NSString *const kCAFilterInputRefractionDistance1 = @"inputRefractionDistance1";
NSString *const kCAFilterInputRefractionHeight = @"inputRefractionHeight";
NSString *const kCAFilterInputRefractionOffset = @"inputRefractionOffset";
NSString *const kCAFilterInputRefractionOpacity = @"inputRefractionOpacity";
NSString *const kCAFilterInputSDRGradientDistance0 = @"inputSDRGradientDistance0";
NSString *const kCAFilterInputSDRGradientDistance1 = @"inputSDRGradientDistance1";
NSString *const kCAFilterInputSDRHoldingToneEnabled = @"inputSDRHoldingToneEnabled";
NSString *const kCAFilterInputSDRHoldingToneWhite = @"inputSDRHoldingToneWhite";
NSString *const kCAFilterInputSDRShadowOpacity = @"inputSDRShadowOpacity";
NSString *const kCAFilterInputShadowAmount = @"inputShadowAmount";
NSString *const kCAFilterInputShadowBlurRadius = @"inputShadowBlurRadius";
NSString *const kCAFilterInputShadowColorMatrixBlack = @"inputShadowColorMatrixBlack";
NSString *const kCAFilterInputShadowColorMatrixFillColor = @"inputShadowColorMatrixFillColor";
NSString *const kCAFilterInputShadowColorMatrixSaturation = @"inputShadowColorMatrixSaturation";
NSString *const kCAFilterInputShadowColorMatrixWhite = @"inputShadowColorMatrixWhite";
NSString *const kCAFilterInputShadowDistanceOffset = @"inputShadowDistanceOffset";
NSString *const kCAFilterInputShadowHeight = @"inputShadowHeight";
NSString *const kCAFilterInputShadowOffset = @"inputShadowOffset";
NSString *const kCAFilterInputShadowOpacity = @"inputShadowOpacity";
NSString *const kCAFilterInputShadowRadius = @"inputShadowRadius";
NSString *const kCAFilterInputShadowVibrancyContribution = @"inputShadowVibrancyContribution";
NSString *const kCAFilterInputSourceSublayerName = @"inputSourceSublayerName";
NSString *const kCAFilterPlusDIgnoreAlpha = @"plusDIgnoreAlpha";
NSString *const kCASDFElementLayerModeBounds = @"bounds";
NSString *const kCASDFElementLayerModeContents = @"contents";
NSString *const kCASDFElementLayerOperationSubtraction = @"subtraction";
NSString *const kCASDFElementLayerOperationUnion = @"union";

// kCALayerCornerRadiusAutomaticPill: iOS 27 stores the quiet NaN 0x7FFC000000000000.
const CGFloat kCALayerCornerRadiusAutomaticPill = __builtin_nan("0x4000000000000");

// ---------------------------------------------------------------------------------------------
// CALayer additions (new in 18-27). Stored in associated objects; added only if iOS 16 lacks them.
// ---------------------------------------------------------------------------------------------
static id EncoreGet(id o, const void *key) { return objc_getAssociatedObject(o, key); }
static void EncoreSet(id o, const void *key, id v) { objc_setAssociatedObject(o, key, v, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }

#define NUM_PROP(T, getter, Setter, conv, defval)                                                    \
    -(T)getter { NSNumber *n = EncoreGet(self, @selector(getter)); return n ? [n conv] : (defval); } \
    -(void)set##Setter : (T)v { EncoreSet(self, @selector(getter), @(v)); }
#define OBJ_PROP(T, getter, Setter, defval)                                                          \
    -(T)getter { T o = EncoreGet(self, @selector(getter)); return o ?: (defval); }                   \
    -(void)set##Setter : (T)v { EncoreSet(self, @selector(getter), [v copy]); }

// Pill corner radius: kCALayerCornerRadiusAutomaticPill (NaN) means min(width, height) / 2 and
// follows the bounds. Layers using it are tracked so setBounds: only pays when one exists.
static int EncorePillLayers;
static const void *EncorePillKey = &EncorePillKey;
static void (*EncoreOrigSetCornerRadius)(id, SEL, CGFloat);
static void (*EncoreOrigSetBounds)(id, SEL, CGRect);

static void EncoreApplyPill(CALayer *layer) {
    CGRect b = layer.bounds;
    EncoreOrigSetCornerRadius(layer, @selector(setCornerRadius:), MIN(b.size.width, b.size.height) / 2);
}

static void EncoreSetCornerRadius(CALayer *self, SEL _cmd, CGFloat radius) {
    BOOL wasPill = EncoreGet(self, EncorePillKey) != nil;
    if (isnan(radius)) {
        if (!wasPill) {
            EncoreSet(self, EncorePillKey, @YES);
            __atomic_fetch_add(&EncorePillLayers, 1, __ATOMIC_RELAXED);
        }
        EncoreApplyPill(self);
        return;
    }
    if (wasPill) {
        EncoreSet(self, EncorePillKey, nil);
        __atomic_fetch_sub(&EncorePillLayers, 1, __ATOMIC_RELAXED);
    }
    EncoreOrigSetCornerRadius(self, _cmd, radius);
}

static void EncoreSetBounds(CALayer *self, SEL _cmd, CGRect bounds) {
    EncoreOrigSetBounds(self, _cmd, bounds);
    if (__atomic_load_n(&EncorePillLayers, __ATOMIC_RELAXED) > 0 && EncoreGet(self, EncorePillKey)) EncoreApplyPill(self);
}

@interface EncoreModernLayerAdditions : NSObject
@end

@implementation EncoreModernLayerAdditions

// --- CALayer: HDR / EDR (iPhone X: SDR panel, so state only) ---
-(NSString *)preferredDynamicRange { NSString *s = EncoreGet(self, @selector(preferredDynamicRange)); return s ?: CADynamicRangeStandard; }
-(void)setPreferredDynamicRange:(NSString *)v { EncoreSet(self, @selector(preferredDynamicRange), [v copy]); }
-(NSString *)toneMapMode { NSString *s = EncoreGet(self, @selector(toneMapMode)); return s ?: CAToneMapModeAutomatic; }
-(void)setToneMapMode:(NSString *)v { EncoreSet(self, @selector(toneMapMode), [v copy]); }
NUM_PROP(CGFloat, contentsHeadroom, ContentsHeadroom, doubleValue, 0)
NUM_PROP(CGFloat, contentsEDRStrength, ContentsEDRStrength, doubleValue, 0)
NUM_PROP(CGFloat, contentsCDRStrength, ContentsCDRStrength, doubleValue, 0)
NUM_PROP(CGFloat, contentsMaximumDesiredEDR, ContentsMaximumDesiredEDR, doubleValue, 0)
NUM_PROP(CGFloat, displayMaximumDesiredEDR, DisplayMaximumDesiredEDR, doubleValue, 0)
NUM_PROP(BOOL, allowsLimitedHeadroom, AllowsLimitedHeadroom, boolValue, NO)
// --- CALayer: effects state SwiftUICore sets for glass/punchout (inert here) ---
NUM_PROP(BOOL, skipHitTesting, SkipHitTesting, boolValue, NO)
NUM_PROP(BOOL, punchoutShadow, PunchoutShadow, boolValue, NO)
NUM_PROP(BOOL, softRim, SoftRim, boolValue, NO)
NUM_PROP(BOOL, rimPathIsBounds, RimPathIsBounds, boolValue, NO)
NUM_PROP(BOOL, borderPathIsBounds, BorderPathIsBounds, boolValue, NO)
NUM_PROP(BOOL, allowsCornerContentsEdgeEffects, AllowsCornerContentsEdgeEffects, boolValue, NO)
NUM_PROP(BOOL, allowsColorMatching, AllowsColorMatching, boolValue, YES)
NUM_PROP(BOOL, systemEffectRoot, SystemEffectRoot, boolValue, NO)
NUM_PROP(BOOL, wantsPreciseOpaqueShape, WantsPreciseOpaqueShape, boolValue, NO)
NUM_PROP(BOOL, rasterizeInParentSpace, RasterizeInParentSpace, boolValue, NO)
NUM_PROP(BOOL, allowedContentsHideSublayers, AllowedContentsHideSublayers, boolValue, NO)
NUM_PROP(BOOL, wantsDynamicContentScaling, WantsDynamicContentScaling, boolValue, NO)
NUM_PROP(CGFloat, rimWidth, RimWidth, doubleValue, 0)
NUM_PROP(CGFloat, rimOpacity, RimOpacity, doubleValue, 0)
NUM_PROP(CGFloat, borderOffset, BorderOffset, doubleValue, 0)
-(CGColorRef)rimColor { id c = EncoreGet(self, @selector(rimColor)); return c ? (__bridge CGColorRef)c : NULL; }
-(void)setRimColor:(CGColorRef)c { EncoreSet(self, @selector(rimColor), (__bridge id)c); }

// --- CABackdropLayer ---
NUM_PROP(BOOL, allowsFilteredLuma, AllowsFilteredLuma, boolValue, NO)
NUM_PROP(BOOL, tracksLumaWhileHidden, TracksLumaWhileHidden, boolValue, NO)
NUM_PROP(BOOL, preallocatesScreenArea, PreallocatesScreenArea, boolValue, NO)
NUM_PROP(BOOL, disableFilterCache, DisableFilterCache, boolValue, NO)
NUM_PROP(BOOL, inverseMeshed, InverseMeshed, boolValue, NO)
-(BOOL)isInverseMeshed { return [self inverseMeshed]; }
NUM_PROP(BOOL, sourceSublayerDefinesBounds, SourceSublayerDefinesBounds, boolValue, NO)
NUM_PROP(CGFloat, updateRate, UpdateRate, doubleValue, 0)
NUM_PROP(CGFloat, lumaUpdateRate, LumaUpdateRate, doubleValue, 0)
-(CGRect)lumaSubrect { NSValue *v = EncoreGet(self, @selector(lumaSubrect)); CGRect r = CGRectZero; if (v) [v getValue:&r]; return r; }
-(void)setLumaSubrect:(CGRect)r { EncoreSet(self, @selector(lumaSubrect), [NSValue valueWithBytes:&r objCType:@encode(CGRect)]); }

// --- CAPresentationModifierGroup: iOS 16 has flushWithTransaction ---
-(void)flushWithTransactionAndTargetTime:(CFTimeInterval)t { [(id)self performSelector:NSSelectorFromString(@"flushWithTransaction")]; }
-(void)flushWithTargetTime:(CFTimeInterval)t { [(id)self performSelector:NSSelectorFromString(@"flushWithTransaction")]; }
-(void)flushLocallyWithTargetTime:(CFTimeInterval)t { [(id)self performSelector:NSSelectorFromString(@"flushWithTransaction")]; }

// --- CADisplayLink class methods ---
+(CADisplayLink *)displayLinkWithSystemIdentifier:(id)ident target:(id)target selector:(SEL)sel {
    return [CADisplayLink displayLinkWithTarget:target selector:sel];
}
+(CFTimeInterval)earlyWakeupOffset { return 0; }
+(void)setEarlyWakeupOffset:(CFTimeInterval)o {}
-(CFTimeInterval)localEarlyWakeupOffset { return 0; }
-(void)setLocalEarlyWakeupOffset:(CFTimeInterval)o {}

static void EncoreAdd(Class target, Class source, BOOL meta) {
    unsigned n = 0;
    Class from = meta ? object_getClass(source) : source;
    Class to = meta ? object_getClass(target) : target;
    Method *list = class_copyMethodList(from, &n);
    for (unsigned i = 0; i < n; i++) {
        SEL s = method_getName(list[i]);
        if (s != @selector(load) && !class_getInstanceMethod(to, s)) class_addMethod(to, s, method_getImplementation(list[i]), method_getTypeEncoding(list[i]));
    }
    free(list);
}

static BOOL EncoreHasSelector(Class c, const char *names[], unsigned count, SEL s) {
    for (unsigned i = 0; i < count; i++) if (sel_isEqual(s, sel_registerName(names[i]))) return YES;
    return NO;
}

+(void)load {
    // Each group goes to the class that owns it on iOS 27.
    static const char *backdrop[] = {"allowsFilteredLuma", "setAllowsFilteredLuma:", "tracksLumaWhileHidden", "setTracksLumaWhileHidden:",
        "preallocatesScreenArea", "setPreallocatesScreenArea:", "disableFilterCache", "setDisableFilterCache:", "inverseMeshed",
        "setInverseMeshed:", "isInverseMeshed", "sourceSublayerDefinesBounds", "setSourceSublayerDefinesBounds:", "updateRate",
        "setUpdateRate:", "lumaUpdateRate", "setLumaUpdateRate:", "lumaSubrect", "setLumaSubrect:"};
    static const char *modifier[] = {"flushWithTransactionAndTargetTime:", "flushWithTargetTime:", "flushLocallyWithTargetTime:"};
    static const char *displayLinkInst[] = {"localEarlyWakeupOffset", "setLocalEarlyWakeupOffset:"};
    Class layer = [CALayer class];
    Class backdropClass = NSClassFromString(@"CABackdropLayer");
    Class modifierClass = NSClassFromString(@"CAPresentationModifierGroup");
    unsigned n = 0;
    Method *list = class_copyMethodList(self, &n);
    for (unsigned i = 0; i < n; i++) {
        SEL s = method_getName(list[i]);
        Class to = layer;
        if (EncoreHasSelector(self, backdrop, sizeof(backdrop) / sizeof(*backdrop), s)) to = backdropClass;
        else if (EncoreHasSelector(self, modifier, sizeof(modifier) / sizeof(*modifier), s)) to = modifierClass;
        else if (EncoreHasSelector(self, displayLinkInst, sizeof(displayLinkInst) / sizeof(*displayLinkInst), s)) to = [CADisplayLink class];
        if (to && !class_getInstanceMethod(to, s)) class_addMethod(to, s, method_getImplementation(list[i]), method_getTypeEncoding(list[i]));
    }
    free(list);
    EncoreAdd([CADisplayLink class], self, YES);

    // Pill corner radius.
    Method m = class_getInstanceMethod(layer, @selector(setCornerRadius:));
    if (m && !EncoreOrigSetCornerRadius) {
        EncoreOrigSetCornerRadius = (void *)method_getImplementation(m);
        method_setImplementation(m, (IMP)EncoreSetCornerRadius);
    }
    m = class_getInstanceMethod(layer, @selector(setBounds:));
    if (m && !EncoreOrigSetBounds) {
        EncoreOrigSetBounds = (void *)method_getImplementation(m);
        method_setImplementation(m, (IMP)EncoreSetBounds);
    }
}
@end

// ---------------------------------------------------------------------------------------------
// CASDF*: Liquid Glass SDF classes as inert property holders (names, properties and kinds as in
// iOS 27 QuartzCore; the render server of iOS 16 cannot draw them).
// ---------------------------------------------------------------------------------------------
@interface CASDFEffect : NSObject <NSCopying, NSSecureCoding>
+ (NSString *)name;
- (NSString *)name;
- (void)configureLayer:(CALayer *)layer transaction:(id)transaction;
@end

@implementation CASDFEffect
+ (BOOL)supportsSecureCoding { return YES; }
+ (NSString *)name { return @"Effect"; }
- (NSString *)name { return [[self class] name]; }
- (id)copyWithZone:(NSZone *)zone { return [[[self class] allocWithZone:zone] init]; }
- (instancetype)initWithCoder:(NSCoder *)coder { return [self init]; }
- (void)encodeWithCoder:(NSCoder *)coder {}
- (void)configureLayer:(CALayer *)layer transaction:(id)transaction {}
@end

@interface CASDFVisualizationEffect : CASDFEffect
@end
@implementation CASDFVisualizationEffect
+ (NSString *)name { return @"Visualization"; }
@end


// Generated from the iOS 27 QuartzCore class dump (properties and kinds).
@interface CASDFFillEffect : CASDFEffect
@property (nonatomic) CGColorRef color;
@end

@implementation CASDFFillEffect
@synthesize color = _color;
- (void)setColor:(CGColorRef)v { if (_color != v) { CGColorRelease(_color); _color = CGColorRetain(v); } }
+ (NSString *)name { return @"Fill"; }
- (id)copyWithZone:(NSZone *)zone {
    CASDFFillEffect *c = [super copyWithZone:zone];
    c.color = _color;
    return c;
}
- (void)dealloc { CGColorRelease(_color); }
@end

@interface CASDFGlassDisplacementEffect : CASDFEffect
@property (nonatomic) double height;
@property (nonatomic) double curvature;
@property (nonatomic) double angle;
@property (nonatomic) double maskOffset;
@end

@implementation CASDFGlassDisplacementEffect
@synthesize height = _height;
@synthesize curvature = _curvature;
@synthesize angle = _angle;
@synthesize maskOffset = _maskOffset;
+ (NSString *)name { return @"Glass Displacement"; }
- (id)copyWithZone:(NSZone *)zone {
    CASDFGlassDisplacementEffect *c = [super copyWithZone:zone];
    c.height = _height;
    c.curvature = _curvature;
    c.angle = _angle;
    c.maskOffset = _maskOffset;
    return c;
}
@end

@interface CASDFGlassHighlightEffect : CASDFEffect
@property (nonatomic) CGColorRef color;
@property (nonatomic) double height;
@property (nonatomic) double angle;
@property (nonatomic) double spread;
@property (nonatomic) double amount;
@property (nonatomic) double curvature;
@property (nonatomic) BOOL global;
@end

@implementation CASDFGlassHighlightEffect
@synthesize color = _color;
- (void)setColor:(CGColorRef)v { if (_color != v) { CGColorRelease(_color); _color = CGColorRetain(v); } }
@synthesize height = _height;
@synthesize angle = _angle;
@synthesize spread = _spread;
@synthesize amount = _amount;
@synthesize curvature = _curvature;
@synthesize global = _global;
+ (NSString *)name { return @"Glass Highlight"; }
- (id)copyWithZone:(NSZone *)zone {
    CASDFGlassHighlightEffect *c = [super copyWithZone:zone];
    c.color = _color;
    c.height = _height;
    c.angle = _angle;
    c.spread = _spread;
    c.amount = _amount;
    c.curvature = _curvature;
    c.global = _global;
    return c;
}
- (void)dealloc { CGColorRelease(_color); }
@end

@interface CASDFGradientContourEffect : CASDFEffect
@property (nonatomic) CGColorRef startColor;
@property (nonatomic) CGColorRef endColor;
@property (nonatomic) double angle;
@property (nonatomic) double radius;
@property (nonatomic) double shadowEffectOffset;
@property (nonatomic) double shadowGradientStart;
@property (nonatomic) double shadowGradientEnd;
@property (nonatomic) double shadowAlpha;
@property (nonatomic) double gradientOffset;
@end

@implementation CASDFGradientContourEffect
@synthesize startColor = _startColor;
- (void)setStartColor:(CGColorRef)v { if (_startColor != v) { CGColorRelease(_startColor); _startColor = CGColorRetain(v); } }
@synthesize endColor = _endColor;
- (void)setEndColor:(CGColorRef)v { if (_endColor != v) { CGColorRelease(_endColor); _endColor = CGColorRetain(v); } }
@synthesize angle = _angle;
@synthesize radius = _radius;
@synthesize shadowEffectOffset = _shadowEffectOffset;
@synthesize shadowGradientStart = _shadowGradientStart;
@synthesize shadowGradientEnd = _shadowGradientEnd;
@synthesize shadowAlpha = _shadowAlpha;
@synthesize gradientOffset = _gradientOffset;
+ (NSString *)name { return @"Gradient Contour"; }
- (id)copyWithZone:(NSZone *)zone {
    CASDFGradientContourEffect *c = [super copyWithZone:zone];
    c.startColor = _startColor;
    c.endColor = _endColor;
    c.angle = _angle;
    c.radius = _radius;
    c.shadowEffectOffset = _shadowEffectOffset;
    c.shadowGradientStart = _shadowGradientStart;
    c.shadowGradientEnd = _shadowGradientEnd;
    c.shadowAlpha = _shadowAlpha;
    c.gradientOffset = _gradientOffset;
    return c;
}
- (void)dealloc { CGColorRelease(_startColor); CGColorRelease(_endColor); }
@end

@interface CASDFGradientEffect : CASDFEffect
@property (nonatomic, copy) NSArray *colors;
@property (nonatomic, copy) NSArray *distances;
@property (nonatomic, copy) NSArray *interpolations;
@property (nonatomic) BOOL premultiplied;
@end

@implementation CASDFGradientEffect
@synthesize colors = _colors;
@synthesize distances = _distances;
@synthesize interpolations = _interpolations;
@synthesize premultiplied = _premultiplied;
+ (NSString *)name { return @"Gradient"; }
- (id)copyWithZone:(NSZone *)zone {
    CASDFGradientEffect *c = [super copyWithZone:zone];
    c.colors = _colors;
    c.distances = _distances;
    c.interpolations = _interpolations;
    c.premultiplied = _premultiplied;
    return c;
}
@end

@interface CASDFKeyFillHighlightEffect : CASDFEffect
@property (nonatomic) CGColorRef keyColor;
@property (nonatomic) double keyHeightScale;
@property (nonatomic) double keyHeightOffset;
@property (nonatomic) double keySpreadScale;
@property (nonatomic) double keySpreadOffset;
@property (nonatomic) CGColorRef fillColor;
@property (nonatomic) double fillHeightScale;
@property (nonatomic) double fillHeightOffset;
@property (nonatomic) double fillSpreadScale;
@property (nonatomic) double fillSpreadOffset;
@property (nonatomic) double keyHeight;
@property (nonatomic) double keyAngle;
@property (nonatomic) double keySpread;
@property (nonatomic) double keyAmount;
@property (nonatomic) double fillHeight;
@property (nonatomic) double fillAngle;
@property (nonatomic) double fillSpread;
@property (nonatomic) double fillAmount;
@property (nonatomic) double diffuseHeightScale;
@property (nonatomic) double diffuseAmountScale;
@property (nonatomic) double diffuseSpreadScale;
@property (nonatomic) double curvature;
@property (nonatomic) BOOL global;
@end

@implementation CASDFKeyFillHighlightEffect
@synthesize keyColor = _keyColor;
- (void)setKeyColor:(CGColorRef)v { if (_keyColor != v) { CGColorRelease(_keyColor); _keyColor = CGColorRetain(v); } }
@synthesize keyHeightScale = _keyHeightScale;
@synthesize keyHeightOffset = _keyHeightOffset;
@synthesize keySpreadScale = _keySpreadScale;
@synthesize keySpreadOffset = _keySpreadOffset;
@synthesize fillColor = _fillColor;
- (void)setFillColor:(CGColorRef)v { if (_fillColor != v) { CGColorRelease(_fillColor); _fillColor = CGColorRetain(v); } }
@synthesize fillHeightScale = _fillHeightScale;
@synthesize fillHeightOffset = _fillHeightOffset;
@synthesize fillSpreadScale = _fillSpreadScale;
@synthesize fillSpreadOffset = _fillSpreadOffset;
@synthesize keyHeight = _keyHeight;
@synthesize keyAngle = _keyAngle;
@synthesize keySpread = _keySpread;
@synthesize keyAmount = _keyAmount;
@synthesize fillHeight = _fillHeight;
@synthesize fillAngle = _fillAngle;
@synthesize fillSpread = _fillSpread;
@synthesize fillAmount = _fillAmount;
@synthesize diffuseHeightScale = _diffuseHeightScale;
@synthesize diffuseAmountScale = _diffuseAmountScale;
@synthesize diffuseSpreadScale = _diffuseSpreadScale;
@synthesize curvature = _curvature;
@synthesize global = _global;
+ (NSString *)name { return @"Key Fill Highlight"; }
- (id)copyWithZone:(NSZone *)zone {
    CASDFKeyFillHighlightEffect *c = [super copyWithZone:zone];
    c.keyColor = _keyColor;
    c.keyHeightScale = _keyHeightScale;
    c.keyHeightOffset = _keyHeightOffset;
    c.keySpreadScale = _keySpreadScale;
    c.keySpreadOffset = _keySpreadOffset;
    c.fillColor = _fillColor;
    c.fillHeightScale = _fillHeightScale;
    c.fillHeightOffset = _fillHeightOffset;
    c.fillSpreadScale = _fillSpreadScale;
    c.fillSpreadOffset = _fillSpreadOffset;
    c.keyHeight = _keyHeight;
    c.keyAngle = _keyAngle;
    c.keySpread = _keySpread;
    c.keyAmount = _keyAmount;
    c.fillHeight = _fillHeight;
    c.fillAngle = _fillAngle;
    c.fillSpread = _fillSpread;
    c.fillAmount = _fillAmount;
    c.diffuseHeightScale = _diffuseHeightScale;
    c.diffuseAmountScale = _diffuseAmountScale;
    c.diffuseSpreadScale = _diffuseSpreadScale;
    c.curvature = _curvature;
    c.global = _global;
    return c;
}
- (void)dealloc { CGColorRelease(_keyColor); CGColorRelease(_fillColor); }
@end

@interface CASDFOutputEffect : CASDFEffect
@property (nonatomic) double minimum;
@property (nonatomic) double maximum;
@end

@implementation CASDFOutputEffect
@synthesize minimum = _minimum;
@synthesize maximum = _maximum;
+ (NSString *)name { return @"Output"; }
- (id)copyWithZone:(NSZone *)zone {
    CASDFOutputEffect *c = [super copyWithZone:zone];
    c.minimum = _minimum;
    c.maximum = _maximum;
    return c;
}
@end

@interface CASDFShadowEffect : CASDFEffect
@property (nonatomic) CGColorRef color;
@property (nonatomic) double radius;
@property (nonatomic) CGSize offset;
@property (nonatomic) BOOL punchout;
@property (nonatomic) BOOL invert;
@end

@implementation CASDFShadowEffect
@synthesize color = _color;
- (void)setColor:(CGColorRef)v { if (_color != v) { CGColorRelease(_color); _color = CGColorRetain(v); } }
@synthesize radius = _radius;
@synthesize offset = _offset;
@synthesize punchout = _punchout;
@synthesize invert = _invert;
+ (NSString *)name { return @"Shadow"; }
- (id)copyWithZone:(NSZone *)zone {
    CASDFShadowEffect *c = [super copyWithZone:zone];
    c.color = _color;
    c.radius = _radius;
    c.offset = _offset;
    c.punchout = _punchout;
    c.invert = _invert;
    return c;
}
- (void)dealloc { CGColorRelease(_color); }
@end

@interface CASDFLayer : CALayer
@property (nonatomic, strong) CASDFEffect *effect;
@property (nonatomic) double smoothness;
@property (nonatomic) double gaussianRadius;
@property (nonatomic) double effectOffset;
@property (nonatomic) BOOL mergeElements;
@property (nonatomic) BOOL experimentalCulling;
@end

@implementation CASDFLayer
@synthesize effect = _effect;
@synthesize smoothness = _smoothness;
@synthesize gaussianRadius = _gaussianRadius;
@synthesize effectOffset = _effectOffset;
@synthesize mergeElements = _mergeElements;
@synthesize experimentalCulling = _experimentalCulling;
@end

@interface CASDFElementLayer : CALayer
@property (nonatomic, copy) NSString *mode;
@property (nonatomic) double contentsZeroValueDistance;
@property (nonatomic) double contentsOneValueDistance;
@property (nonatomic, copy) NSString *operation;
@property (nonatomic) double gradientOvalization;
@property (nonatomic) BOOL hitTestsAsFill;
@end

@implementation CASDFElementLayer
@synthesize mode = _mode;
@synthesize contentsZeroValueDistance = _contentsZeroValueDistance;
@synthesize contentsOneValueDistance = _contentsOneValueDistance;
@synthesize operation = _operation;
@synthesize gradientOvalization = _gradientOvalization;
@synthesize hitTestsAsFill = _hitTestsAsFill;
@end

// ---------------------------------------------------------------------------------------------
// CAMetalDisplayLink (QuartzCore, iOS 17): display link that hands out CAMetalLayer drawables.
// iOS 16 QuartzCore has no equivalent; this one never fires (DesignLibrary's Metal 4 renderer is
// unreachable here), so it only keeps its configuration.
// ---------------------------------------------------------------------------------------------
// Update objects (CAMetalDisplayLinkUpdate) are never produced, as the link never fires.
@implementation CAMetalDisplayLink {
    CAMetalLayer *_layer;
}
@synthesize delegate = _delegate;
@synthesize preferredFrameLatency = _preferredFrameLatency;
@synthesize preferredFrameRateRange = _preferredFrameRateRange;
@synthesize paused = _paused;
- (instancetype)initWithMetalLayer:(CAMetalLayer *)layer {
    if ((self = [super init])) {
        _layer = layer;
        _preferredFrameLatency = 2;
    }
    return self;
}
- (void)addToRunLoop:(NSRunLoop *)runLoop forMode:(NSRunLoopMode)mode {}
- (void)removeFromRunLoop:(NSRunLoop *)runLoop forMode:(NSRunLoopMode)mode {}
- (void)invalidate { _delegate = nil; }
@end
