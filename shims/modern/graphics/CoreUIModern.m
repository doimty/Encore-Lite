// CoreUI additions for SF Symbol lookups by the iOS 27 SwiftUI family (graphics seam, "phase 1").
//
// iOS 27 CoreUI has continuous glyph size/weight lookups, a locale on every lookup and a layer
// model (CUIVectorGlyphLayer) for the symbol renderer. iOS 16 CoreUI has the discrete lookups only.
// Phase 1 keeps iOS 16 CoreUI: new lookup selectors forward to the iOS 16 signatures (locale dropped,
// continuous size/weight mapped to the nearest discrete glyph size/weight), and the layer accessors
// answer with one layer holding the whole glyph outline, so static symbols draw and symbol effects
// have nothing to animate. Added only where iOS 16 CoreUI has no implementation.
#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import <math.h>

#define ENCORE_EXPORT __attribute__((visibility("default"), used))

// Continuous size/weight axes, as in CoreUI 27 (__TEXT.__const doubles).
ENCORE_EXPORT const double _CUIVectorGlyphContinuousSizeSmall = 1.0;
ENCORE_EXPORT const double _CUIVectorGlyphContinuousSizeMedium = 1.276;
ENCORE_EXPORT const double _CUIVectorGlyphContinuousSizeLarge = 1.647;
ENCORE_EXPORT const double _CUIVectorGlyphContinuousWeightUltralight = -0.8;
ENCORE_EXPORT const double _CUIVectorGlyphContinuousWeightThin = -0.6;
ENCORE_EXPORT const double _CUIVectorGlyphContinuousWeightLight = -0.4;
ENCORE_EXPORT const double _CUIVectorGlyphContinuousWeightRegular = 0.0;
ENCORE_EXPORT const double _CUIVectorGlyphContinuousWeightMedium = 0.23;
ENCORE_EXPORT const double _CUIVectorGlyphContinuousWeightSemibold = 0.3;
ENCORE_EXPORT const double _CUIVectorGlyphContinuousWeightBold = 0.4;
ENCORE_EXPORT const double _CUIVectorGlyphContinuousWeightHeavy = 0.56;
ENCORE_EXPORT const double _CUIVectorGlyphContinuousWeightBlack = 0.62;

static const double kSizes[3] = {1.0, 1.276, 1.647};
static const double kWeights[9] = {-0.8, -0.6, -0.4, 0.0, 0.23, 0.3, 0.4, 0.56, 0.62};

// iOS 16 discrete values: size 1...3 (small, medium, large), weight 1...9 (ultralight ... black).
static long long NearestIndex(double value, const double *table, int count) {
    int best = 0;
    for (int i = 1; i < count; i++)
        if (fabs(table[i] - value) < fabs(table[best] - value)) best = i;
    return best + 1;
}

// ---------------------------------------------------------------------------------------------
// CUIVectorGlyphPath: a layer's "referencePath". RenderBox 27 builds a symbol layer from
// -[layer referenceShape], which it passes to RBPathMakeWithCGPath; a layer without one draws nothing,
// which left every resizable symbol blank. referencePath is only asked for stroke keyframes.
// ---------------------------------------------------------------------------------------------
typedef struct {
    float totalLength;
    float *subpathLengths;
    void *elementLengths;
    unsigned long long *elementToSubpath;
    unsigned long long numSubpaths, numElements;
} EncoreGlyphPathLengths;

@interface CUIVectorGlyphPath : NSObject <NSCopying>
@end

@implementation CUIVectorGlyphPath {
    CGPathRef _path;
}
- (instancetype)initWithCGPath:(CGPathRef)path {
    if ((self = [super init])) _path = path ? CGPathRetain(path) : NULL;
    return self;
}
- (void)dealloc { if (_path) CGPathRelease(_path); }
- (id)copyWithZone:(NSZone *)zone { return self; }
- (id)path { return (__bridge id)_path; }
- (long long)subpathCount { return 1; }
- (id)clipStrokeKeyframes { return nil; }
- (id)encodedClipStrokeKeyframes { return nil; }
- (EncoreGlyphPathLengths)lengthData { return (EncoreGlyphPathLengths){0}; }
- (id)createSubpaths { return _path ? [[NSArray alloc] initWithObjects:(__bridge id)_path, nil] : [[NSArray alloc] init]; }
- (id)createCopyApplyingTransform:(CGAffineTransform)transform {
    CGPathRef copy = _path ? CGPathCreateCopyByTransformingPath(_path, &transform) : NULL;
    CUIVectorGlyphPath *result = [[CUIVectorGlyphPath alloc] initWithCGPath:copy];
    if (copy) CGPathRelease(copy);
    return result;
}
@end

// ---------------------------------------------------------------------------------------------
// CUIVectorGlyphLayer: layer of a symbol (name, drawing attributes, outline). iOS 16 CoreUI draws
// layers through the glyph itself, so these carry the outline and neutral drawing attributes.
// ---------------------------------------------------------------------------------------------
@interface CUIVectorGlyphLayer : NSObject
@property (nonatomic, readonly) NSString *name;
@property (nonatomic, readonly) NSUInteger index;
@property (nonatomic, readonly) NSArray *tags;
@property (nonatomic, readonly) NSUInteger motionGroup;
@property (nonatomic, readonly) BOOL alwaysPulses, alwaysRotates, alwaysBreathes, isEraserLayer, gradientAlignsToLayer, isPassthrough;
@property (nonatomic, readonly) BOOL supportsVariableDraw, participatesInVariableDraw, needsWideGamut;
@property (nonatomic, readonly) double opacity, valueThreshold, variableDrawOffset, variableDrawLength, strokeWidth;
@property (nonatomic, readonly) int lineCap, lineJoin;
@property (nonatomic, readonly) long long gradientType;
@property (nonatomic, readonly) id drawAttachments;
@property (nonatomic, readonly) id referenceShape;
@property (nonatomic, readonly) id referencePath;
@property (nonatomic, readonly) NSArray *sublayers;
@property (nonatomic, weak) id delegate;
- (instancetype)initWithName:(NSString *)name index:(NSUInteger)index path:(CGPathRef)path;
- (CGPathRef)path;
- (CGPathRef)pathAtScale:(CGFloat)scale;
@end

@implementation CUIVectorGlyphLayer {
    NSString *_name;
    NSUInteger _index;
    CGPathRef _path;
    CUIVectorGlyphPath *_outline;
}
- (instancetype)initWithName:(NSString *)name index:(NSUInteger)index path:(CGPathRef)path {
    if ((self = [super init])) {
        _name = [name copy];
        _index = index;
        _path = path ? CGPathRetain(path) : NULL;
        _outline = [[CUIVectorGlyphPath alloc] initWithCGPath:path];
    }
    return self;
}
- (void)dealloc { if (_path) CGPathRelease(_path); }
- (NSString *)name { return _name; }
- (NSUInteger)index { return _index; }
- (NSArray *)tags { return @[]; }
- (NSUInteger)motionGroup { return 0; }
- (BOOL)alwaysPulses { return NO; }
- (BOOL)alwaysRotates { return NO; }
- (BOOL)alwaysBreathes { return NO; }
- (BOOL)isEraserLayer { return NO; }
- (BOOL)gradientAlignsToLayer { return NO; }
- (BOOL)isPassthrough { return NO; }
- (BOOL)supportsVariableDraw { return NO; }
- (BOOL)participatesInVariableDraw { return NO; }
- (BOOL)needsWideGamut { return NO; }
- (double)opacity { return 1.0; }
- (double)valueThreshold { return 0; }
- (double)variableDrawOffset { return 0; }
- (double)variableDrawLength { return 1.0; }
- (double)strokeWidth { return 0; }
- (int)lineCap { return 0; }
- (int)lineJoin { return 0; }
- (long long)gradientType { return 0; }
- (id)drawAttachments { return nil; }
- (id)referenceShape { return (__bridge id)_path; }
- (id)referencePath { return _outline; }
- (NSArray *)sublayers { return @[]; }
- (CGPathRef)path { return _path; }
- (CGPathRef)pathAtScale:(CGFloat)scale { return _path; }
- (CGPathRef)shape { return _path; }
- (CGPathRef)shapeAtScale:(CGFloat)scale { return _path; }
- (CGPathRef)copyClipShape { return _path ? CGPathRetain(_path) : NULL; }
@end

@interface CUIVectorGlyphHierarchicalLayer : CUIVectorGlyphLayer
@end
@implementation CUIVectorGlyphHierarchicalLayer
@end

@interface CUIVectorGlyphMulticolorLayer : CUIVectorGlyphLayer
@end
@implementation CUIVectorGlyphMulticolorLayer
@end

// ---------------------------------------------------------------------------------------------
// Additions to CUICatalog / CUINamedVectorGlyph, installed only where iOS 16 has no method.
// ---------------------------------------------------------------------------------------------
@interface EncoreCoreUIAdditions : NSObject
@end

typedef id (*GlyphLookup16)(id, SEL, NSString *, double, long long, long long, long long, long long, double, NSString *);
typedef id (*ImageLookup16)(id, SEL, NSString *, double, long long, long long, long long, long long, long long, long long, NSString *);
typedef id (*VectorImageLookup16)(id, SEL, NSString *, double, long long, long long, NSString *);

@implementation EncoreCoreUIAdditions

// --- CUICatalog ---
- (id)namedVectorGlyphWithName:(NSString *)name scaleFactor:(double)scale deviceIdiom:(long long)idiom layoutDirection:(long long)direction
                     glyphSize:(long long)size glyphWeight:(long long)weight glyphPointSize:(double)pointSize
                appearanceName:(NSString *)appearance locale:(NSLocale *)locale {
    return ((GlyphLookup16)objc_msgSend)(self, @selector(namedVectorGlyphWithName:scaleFactor:deviceIdiom:layoutDirection:glyphSize:glyphWeight:glyphPointSize:appearanceName:),
                                         name, scale, idiom, direction, size, weight, pointSize, appearance);
}

- (id)namedVectorGlyphWithName:(NSString *)name scaleFactor:(double)scale deviceIdiom:(long long)idiom layoutDirection:(long long)direction
           glyphContinuousSize:(double)size glyphContinuousWeight:(double)weight glyphPointSize:(double)pointSize
                appearanceName:(NSString *)appearance locale:(NSLocale *)locale {
    return ((GlyphLookup16)objc_msgSend)(self, @selector(namedVectorGlyphWithName:scaleFactor:deviceIdiom:layoutDirection:glyphSize:glyphWeight:glyphPointSize:appearanceName:),
                                         name, scale, idiom, direction, NearestIndex(size, kSizes, 3), NearestIndex(weight, kWeights, 9),
                                         pointSize, appearance);
}

- (id)imageWithName:(NSString *)name scaleFactor:(double)scale deviceIdiom:(long long)idiom deviceSubtype:(long long)subtype
        displayGamut:(long long)gamut layoutDirection:(long long)direction sizeClassHorizontal:(long long)horizontal
        sizeClassVertical:(long long)vertical appearanceName:(NSString *)appearance locale:(NSLocale *)locale {
    return ((ImageLookup16)objc_msgSend)(self, @selector(imageWithName:scaleFactor:deviceIdiom:deviceSubtype:displayGamut:layoutDirection:sizeClassHorizontal:sizeClassVertical:appearanceName:),
                                         name, scale, idiom, subtype, gamut, direction, horizontal, vertical, appearance);
}

- (id)namedVectorImageWithName:(NSString *)name scaleFactor:(double)scale deviceIdiom:(long long)idiom deviceSubtype:(long long)subtype
                  displayGamut:(long long)gamut layoutDirection:(long long)direction sizeClassHorizontal:(long long)horizontal
             sizeClassVertical:(long long)vertical appearanceName:(NSString *)appearance locale:(NSLocale *)locale {
    return ((ImageLookup16)objc_msgSend)(self, @selector(namedVectorImageWithName:scaleFactor:deviceIdiom:deviceSubtype:displayGamut:layoutDirection:sizeClassHorizontal:sizeClassVertical:appearanceName:),
                                         name, scale, idiom, subtype, gamut, direction, horizontal, vertical, appearance);
}

- (id)namedVectorImageWithName:(NSString *)name scaleFactor:(double)scale displayGamut:(long long)gamut layoutDirection:(long long)direction
                appearanceName:(NSString *)appearance locale:(NSLocale *)locale {
    return ((VectorImageLookup16)objc_msgSend)(self, @selector(namedVectorImageWithName:scaleFactor:displayGamut:layoutDirection:appearanceName:),
                                               name, scale, gamut, direction, appearance);
}

// --- CUINamedVectorGlyph: layer model ---
- (NSArray *)_encoreSingleLayerArray {
    CGPathRef path = ((CGPathRef(*)(id, SEL))objc_msgSend)(self, NSSelectorFromString(@"CGPath"));
    // iOS 16 gives the outline in pixels of the glyph's scale; RenderBox draws the layer's shape in points.
    CGPathRef points = NULL;
    SEL scaleSelector = NSSelectorFromString(@"scale");
    double scale = [self respondsToSelector:scaleSelector] ? ((double(*)(id, SEL))objc_msgSend)(self, scaleSelector) : 1;
    if (path && scale > 1) {
        CGAffineTransform down = CGAffineTransformMakeScale(1 / scale, 1 / scale);
        points = CGPathCreateCopyByTransformingPath(path, &down);
    }
    CUIVectorGlyphLayer *layer = [[CUIVectorGlyphLayer alloc] initWithName:@"Monochrome" index:0 path:points ? points : path];
    if (points) CGPathRelease(points);
    return @[layer];
}
- (NSArray *)monochromeLayers { return [self _encoreSingleLayerArray]; }
- (NSArray *)hierarchicalLayers { return [self _encoreSingleLayerArray]; }
- (NSArray *)paletteLayers { return [self _encoreSingleLayerArray]; }
- (NSArray *)multicolorLayers { return [self _encoreSingleLayerArray]; }

- (CGPoint)metricCenter {
    CGRect r = ((CGRect(*)(id, SEL))objc_msgSend)(self, NSSelectorFromString(@"alignmentRectUnrounded"));
    return CGPointMake(CGRectGetMidX(r), CGRectGetMidY(r));
}
- (CGPoint)rotationAnchor { return [self metricCenter]; }
- (id)symbolDefaults { return nil; }
- (long long)fillStyle { return 0; }
- (void)setFillStyle:(long long)style {}
- (long long)resolvedFillStyle { return 0; }
- (long long)variableMode { return 0; }
- (void)setVariableMode:(long long)mode {}
- (long long)resolvedVariableMode { return 0; }
- (BOOL)hasImageFills { return NO; }
- (NSArray *)fillImageNames { return @[]; }
- (BOOL)canBeInterpolatedWith:(id)other { return NO; }
- (id)requestedLocale { return nil; }

- (double)glyphContinuousSize {
    long long size = ((long long(*)(id, SEL))objc_msgSend)(self, NSSelectorFromString(@"glyphSize"));
    return kSizes[size < 1 ? 0 : size > 3 ? 2 : size - 1];
}
- (double)glyphContinuousWeight {
    long long weight = ((long long(*)(id, SEL))objc_msgSend)(self, NSSelectorFromString(@"glyphWeight"));
    return kWeights[weight < 1 ? 0 : weight > 9 ? 8 : weight - 1];
}
- (id)copyWithContinuousWeight:(double)weight continuousSize:(double)size {
    return [(id)self copy];
}
- (id)copyWithPointSize:(double)pointSize {
    return [(id)self copy];
}
- (id)copyWithPointSize:(double)pointSize continuousWeight:(double)weight continuousSize:(double)size {
    return [(id)self copy];
}

+ (void)load {
    static const char *catalogSelectors[] = {
        "namedVectorGlyphWithName:scaleFactor:deviceIdiom:layoutDirection:glyphSize:glyphWeight:glyphPointSize:appearanceName:locale:",
        "namedVectorGlyphWithName:scaleFactor:deviceIdiom:layoutDirection:glyphContinuousSize:glyphContinuousWeight:glyphPointSize:appearanceName:locale:",
        "imageWithName:scaleFactor:deviceIdiom:deviceSubtype:displayGamut:layoutDirection:sizeClassHorizontal:sizeClassVertical:appearanceName:locale:",
        "namedVectorImageWithName:scaleFactor:deviceIdiom:deviceSubtype:displayGamut:layoutDirection:sizeClassHorizontal:sizeClassVertical:appearanceName:locale:",
        "namedVectorImageWithName:scaleFactor:displayGamut:layoutDirection:appearanceName:locale:",
    };
    static const char *glyphSelectors[] = {
        "monochromeLayers", "hierarchicalLayers", "paletteLayers", "multicolorLayers", "metricCenter", "rotationAnchor", "symbolDefaults",
        "fillStyle", "setFillStyle:", "resolvedFillStyle", "variableMode", "setVariableMode:", "resolvedVariableMode", "hasImageFills",
        "fillImageNames", "canBeInterpolatedWith:", "requestedLocale", "glyphContinuousSize", "glyphContinuousWeight",
        "copyWithContinuousWeight:continuousSize:", "copyWithPointSize:", "copyWithPointSize:continuousWeight:continuousSize:",
    };
    Class catalog = NSClassFromString(@"CUICatalog"), glyph = NSClassFromString(@"CUINamedVectorGlyph");
    void (^install)(Class, const char **, unsigned) = ^(Class target, const char **names, unsigned count) {
        if (!target) return;
        for (unsigned i = 0; i < count; i++) {
            SEL sel = sel_registerName(names[i]);
            Method source = class_getInstanceMethod(self, sel);
            if (source && !class_getInstanceMethod(target, sel))
                class_addMethod(target, sel, method_getImplementation(source), method_getTypeEncoding(source));
        }
    };
    install(catalog, catalogSelectors, sizeof(catalogSelectors) / sizeof(*catalogSelectors));
    // iOS 16 lists designed vector sizes only for the glyph sizes an asset was drawn in, so a custom symbol
    // drawn for medium answers with an empty list at small and large, and SwiftUI 27 then draws nothing.
    // Answer those with the glyph's own reference point size.
    SEL sizes = sel_registerName("knownAvailableVectorSizes");
    Method known = glyph ? class_getInstanceMethod(glyph, sizes) : NULL;
    if (known) {
        id (*original)(id, SEL) = (void *)method_getImplementation(known);
        method_setImplementation(known, imp_implementationWithBlock(^id(id self_) {
            id value = original(self_, sizes);
            if (value && ![value count]) {
                double point = ((double(*)(id, SEL))objc_msgSend)(self_, sel_registerName("referencePointSize"));
                return [value isKindOfClass:NSOrderedSet.class] ? (id)[NSOrderedSet orderedSetWithObject:@(point)] : (id)@[@(point)];
            }
            return value;
        }));
    }
    install(glyph, glyphSelectors, sizeof(glyphSelectors) / sizeof(*glyphSelectors));
    // helper used by the layer accessors
    if (glyph) {
        SEL helper = @selector(_encoreSingleLayerArray);
        Method source = class_getInstanceMethod(self, helper);
        class_addMethod(glyph, helper, method_getImplementation(source), method_getTypeEncoding(source));
    }
}
@end
