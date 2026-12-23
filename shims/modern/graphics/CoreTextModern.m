// CoreText / UIFoundation / CoreFoundation additions for the iOS 27 SwiftUI family (graphics seam).
//
// Provides what iOS 16 lacks and SwiftUICore/SwiftUI/TextAnimationSupport import:
//   CoreText:     CTLineGetRunCount/AtIndex, CTLineGetRangeOfCharacterClusterAtIndex,
//                 CTLineHeightToNSParagraphStyleBaselineInterval[Type],
//                 CTFontDescriptorGetContentSizeCategoryFromIndex, CTFontGetClippingMetrics,
//                 CTFontCopyTallestTextStyleLanguageForString, CTRunDrawWithAttributeOverrides,
//                 CTLineCreateCopyWithAttributeOverrides, CTLineDecoration*, two font attribute
//                 constants, class CTAdaptiveImageGlyph
//   UIFoundation: NSAdaptiveImageGlyph, NSAdaptiveImageGlyphAttributeName, NSTextScale*,
//                 UIFontTextStyleBody
//   CoreFoundation: CFAttributedStringGetStatisticalWritingDirections
// The Swift half (AttributedString.LineHeight/TextAlignment/AdaptiveImageGlyph and the
// AttributeScopes.CoreTextAttributes scope) lives in shims/modern/swift/CoreText.
#import <Foundation/Foundation.h>
#import <CoreText/CoreText.h>
#import <CoreGraphics/CoreGraphics.h>
#import <ImageIO/ImageIO.h>
#import <CommonCrypto/CommonDigest.h>
#import <objc/message.h>
#import <objc/runtime.h>

#pragma clang diagnostic ignored "-Wunguarded-availability-new"
#pragma clang diagnostic ignored "-Wavailability"
#pragma clang diagnostic ignored "-Wobjc-protocol-method-implementation"
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"

#define ENCORE_EXPORT __attribute__((visibility("default"), used))
#define SWIFTCC __attribute__((swiftcall))
#define SWIFT_SELF __attribute__((swift_context))

// ---------------------------------------------------------------------------------------------
// Constants (values read from the iOS 27 cache)
// ---------------------------------------------------------------------------------------------
ENCORE_EXPORT NSString *const kCTFontLineSpacingOverrideAttribute = @"CTFontLineSpacingOverrideAttribute";
ENCORE_EXPORT NSString *const kCTFontTargetEnvironmentAttribute = @"NSCTFontTargetEnvironmentAttribute";
ENCORE_EXPORT NSString *const NSAdaptiveImageGlyphAttributeName = @"CTAdaptiveImageProvider";
ENCORE_EXPORT NSString *const NSTextScaleAttributeName = @"NSTextScale";
ENCORE_EXPORT NSString *const NSTextScaleSecondary = @"NSTextScaleSecondary";
// UIKit exports this on iOS 16; iOS 27 images bind it to UIFoundation.
ENCORE_EXPORT NSString *const UIFontTextStyleBody = @"UICTFontTextStyleBody";

// ---------------------------------------------------------------------------------------------
// CTLine / CTRun
// ---------------------------------------------------------------------------------------------
ENCORE_EXPORT CFIndex CTLineGetRunCount(CTLineRef line) {
    return line ? CFArrayGetCount(CTLineGetGlyphRuns(line)) : 0;
}

// iOS 27 traps on an out-of-range index; NULL is the CoreText convention here.
ENCORE_EXPORT CTRunRef CTLineGetRunAtIndex(CTLineRef line, CFIndex index) {
    if (!line) return NULL;
    CFArrayRef runs = CTLineGetGlyphRuns(line);
    if (index < 0 || index >= CFArrayGetCount(runs)) return NULL;
    return (CTRunRef)CFArrayGetValueAtIndex(runs, index);
}

// Draws the run; the per-glyph attribute overrides (a block returning replacement attributes) are
// not supported by iOS 16 CoreText, so the run draws with its own attributes.
ENCORE_EXPORT void CTRunDrawWithAttributeOverrides(CTRunRef run, CGContextRef context, CFRange range, id overrides) {
    (void)overrides;
    if (run && context) CTRunDraw(run, context, range);
}

ENCORE_EXPORT CTLineRef CTLineCreateCopyWithAttributeOverrides(CTLineRef line, id overrides) {
    (void)overrides;
    return line ? (CTLineRef)CFRetain(line) : NULL;
}

// CTLineDecoration: iOS 27 enumerates underline/strikethrough decoration segments and fragments
// of a line through a block. iOS 16 CoreText draws those itself, so nothing is enumerated.
ENCORE_EXPORT void CTLineDecorationApplyWithBlock(CTLineRef line, const CGAffineTransform *transform, long reserved, id block) {
    (void)line; (void)transform; (void)reserved; (void)block;
}

// Decoration records: u32 kind at +0 (0 segment, 1 fragment), payload from +8, segment color at +0x60.
ENCORE_EXPORT const void *CTLineDecorationGetSegment(const void *decoration) {
    return decoration && *(const uint32_t *)decoration == 0 ? (const char *)decoration + 8 : NULL;
}
ENCORE_EXPORT const void *CTLineDecorationGetFragment(const void *decoration) {
    return decoration && *(const uint32_t *)decoration == 1 ? (const char *)decoration + 8 : NULL;
}
ENCORE_EXPORT CGColorRef CTLineDecorationGetSegmentColor(const void *decoration) {
    return decoration && *(const uint32_t *)decoration == 0 ? *(CGColorRef const *)((const char *)decoration + 0x60) : NULL;
}

// CFRange CTLineGetRangeOfCharacterClusterAtIndex(line, stringIndex, CFArrayRef *glyphs, CGPathRef *outline):
// the character cluster (ligature / combining sequence / glyph group) around `stringIndex`, derived
// from the run glyph-to-string index maps; the outline output is the union of the cluster's glyph
// paths, the array output (iOS 27: glyph records) is an empty array.
ENCORE_EXPORT CFRange CTLineGetRangeOfCharacterClusterAtIndex(CTLineRef line, CFIndex index, CFArrayRef *glyphs, CGPathRef *outline) {
    if (glyphs) *glyphs = NULL;
    if (outline) *outline = NULL;
    CFRange lineRange = line ? CTLineGetStringRange(line) : CFRangeMake(kCFNotFound, 0);
    if (!line || index < lineRange.location || index >= lineRange.location + lineRange.length) return CFRangeMake(kCFNotFound, 0);
    CFIndex start = lineRange.location, end = lineRange.location + lineRange.length;
    CFArrayRef runs = CTLineGetGlyphRuns(line);
    CGMutablePathRef path = outline ? CGPathCreateMutable() : NULL;
    for (CFIndex r = 0; r < CFArrayGetCount(runs); r++) {
        CTRunRef run = (CTRunRef)CFArrayGetValueAtIndex(runs, r);
        CFRange rr = CTRunGetStringRange(run);
        if (index < rr.location || index >= rr.location + rr.length) continue;
        CFIndex count = CTRunGetGlyphCount(run);
        if (count <= 0) { start = rr.location; end = rr.location + rr.length; break; }
        CFIndex *indices = malloc(sizeof(CFIndex) * count);
        CTRunGetStringIndices(run, CFRangeMake(0, 0), indices);
        start = rr.location;
        end = rr.location + rr.length;
        for (CFIndex g = 0; g < count; g++) {
            if (indices[g] <= index && indices[g] > start) start = indices[g];
            if (indices[g] > index && indices[g] < end) end = indices[g];
        }
        if (path) {
            CFDictionaryRef attributes = CTRunGetAttributes(run);
            CTFontRef font = attributes ? (CTFontRef)CFDictionaryGetValue(attributes, kCTFontAttributeName) : NULL;
            CGGlyph *glyphIDs = malloc(sizeof(CGGlyph) * count);
            CGPoint *positions = malloc(sizeof(CGPoint) * count);
            CTRunGetGlyphs(run, CFRangeMake(0, 0), glyphIDs);
            CTRunGetPositions(run, CFRangeMake(0, 0), positions);
            for (CFIndex g = 0; g < count && font; g++) {
                if (indices[g] < start || indices[g] >= end) continue;
                CGAffineTransform t = CGAffineTransformMakeTranslation(positions[g].x, positions[g].y);
                CGPathRef glyphPath = CTFontCreatePathForGlyph(font, glyphIDs[g], &t);
                if (glyphPath) { CGPathAddPath(path, NULL, glyphPath); CGPathRelease(glyphPath); }
            }
            free(glyphIDs);
            free(positions);
        }
        free(indices);
        break;
    }
    if (glyphs) *glyphs = CFArrayCreate(kCFAllocatorDefault, NULL, 0, &kCFTypeArrayCallBacks);
    if (outline) *outline = path;
    return CFRangeMake(start, end - start);
}

// ---------------------------------------------------------------------------------------------
// CTLineHeight -> NSParagraphStyle baseline interval. The argument points at an
// AttributedString.LineHeight (double payload + u8 tag: 0 multiple, 1 leading, 2 exact, 3 variable),
// as in CTLineHeightToNSParagraphStyleBaselineIntervalConverter of iOS 27.
// ---------------------------------------------------------------------------------------------
ENCORE_EXPORT double CTLineHeightToNSParagraphStyleBaselineInterval(const void *lineHeight) {
    if (!lineHeight) return 0;
    double value = *(const double *)lineHeight;
    uint8_t tag = *((const uint8_t *)lineHeight + 8);
    return tag <= 2 ? value : 0;
}

// 1 multiple, 2 leading, 3 exact, 0 variable.
ENCORE_EXPORT uint64_t CTLineHeightToNSParagraphStyleBaselineIntervalType(const void *lineHeight) {
    if (!lineHeight) return 0;
    static const uint64_t types[4] = {1, 2, 3, 0};
    uint8_t tag = *((const uint8_t *)lineHeight + 8);
    return tag < 4 ? types[tag] : 0;
}

// ---------------------------------------------------------------------------------------------
// Fonts
// ---------------------------------------------------------------------------------------------
// The CTFontContentSizeCategory strings of iOS 27 in index order (12 entries, default "L").
ENCORE_EXPORT CFStringRef CTFontDescriptorGetContentSizeCategoryFromIndex(uint32_t index) {
    static const CFStringRef categories[12] = {
        CFSTR("UICTContentSizeCategoryXS"),  CFSTR("UICTContentSizeCategoryS"),   CFSTR("UICTContentSizeCategoryM"),
        CFSTR("UICTContentSizeCategoryL"),   CFSTR("UICTContentSizeCategoryXL"),  CFSTR("UICTContentSizeCategoryXXL"),
        CFSTR("UICTContentSizeCategoryXXXL"), CFSTR("UICTContentSizeCategoryAccessibilityM"),
        CFSTR("UICTContentSizeCategoryAccessibilityL"), CFSTR("UICTContentSizeCategoryAccessibilityXL"),
        CFSTR("UICTContentSizeCategoryAccessibilityXXL"), CFSTR("UICTContentSizeCategoryAccessibilityXXXL"),
    };
    return index < 12 ? categories[index] : CFSTR("UICTContentSizeCategoryL");
}

static uint16_t EncoreBE16(const UInt8 *p) { return (uint16_t)((p[0] << 8) | p[1]); }

// void CTFontGetClippingMetrics(font, CGFloat *ascent, CGFloat *descent): the clipping (Windows)
// ascent/descent of iOS 27 (TFont::GetWinMetrics): usWinAscent/usWinDescent of OS/2 scaled to the
// font size; the typographic ascent/descent when the font has no OS/2 table.
ENCORE_EXPORT void CTFontGetClippingMetrics(CTFontRef font, CGFloat *ascent, CGFloat *descent) {
    CGFloat a = 0, d = 0;
    if (font) {
        CFDataRef os2 = CTFontCopyTable(font, 'OS/2', kCTFontTableOptionNoOptions);
        unsigned upem = CTFontGetUnitsPerEm(font);
        if (os2 && CFDataGetLength(os2) >= 78 && upem) {
            const UInt8 *bytes = CFDataGetBytePtr(os2);
            CGFloat scale = CTFontGetSize(font) / upem;
            a = EncoreBE16(bytes + 74) * scale;
            d = EncoreBE16(bytes + 76) * scale;
        } else {
            a = CTFontGetAscent(font);
            d = CTFontGetDescent(font);
        }
        if (os2) CFRelease(os2);
    }
    if (ascent) *ascent = a;
    if (descent) *descent = d;
}

// The language of the tallest-script text in `string` (scripts whose stacked marks need extra line
// height); NULL when the string only has scripts of ordinary height. Ordered by typical height.
ENCORE_EXPORT CFStringRef CTFontCopyTallestTextStyleLanguageForString(CFStringRef string) {
    if (!string) return NULL;
    static const struct { UniChar from, to; const char *language; } scripts[] = {
        {0x0E00, 0x0E7F, "th"}, {0x0E80, 0x0EFF, "lo"}, {0x1780, 0x17FF, "km"}, {0x1000, 0x109F, "my"},
        {0x0900, 0x097F, "hi"}, {0x0980, 0x09FF, "bn"}, {0x0A00, 0x0A7F, "pa"}, {0x0A80, 0x0AFF, "gu"},
        {0x0B80, 0x0BFF, "ta"}, {0x0C00, 0x0C7F, "te"}, {0x0C80, 0x0CFF, "kn"}, {0x0D00, 0x0D7F, "ml"},
        {0x0D80, 0x0DFF, "si"}, {0x0F00, 0x0FFF, "bo"}, {0x0600, 0x06FF, "ar"}, {0x0750, 0x077F, "ar"},
    };
    const unsigned count = sizeof(scripts) / sizeof(*scripts);
    BOOL found[sizeof(scripts) / sizeof(*scripts)] = {NO};
    CFIndex length = CFStringGetLength(string);
    for (CFIndex i = 0; i < length; i++) {
        UniChar c = CFStringGetCharacterAtIndex(string, i);
        if (c < 0x0600) continue;
        for (unsigned s = 0; s < count; s++) if (c >= scripts[s].from && c <= scripts[s].to) { found[s] = YES; break; }
    }
    for (unsigned s = 0; s < count; s++)
        if (found[s]) return CFStringCreateWithCString(kCFAllocatorDefault, scripts[s].language, kCFStringEncodingUTF8);
    return NULL;
}

// ---------------------------------------------------------------------------------------------
// CoreFoundation: CFAttributedStringGetStatisticalWritingDirections. iOS 27 uses a statistical
// paragraph direction (RTL when 40% of the words are RTL) for NSWritingDirectionNatural and the
// Unicode bidi algorithm otherwise. iOS 16 has the bidi call; the natural case uses it too.
// ---------------------------------------------------------------------------------------------
extern bool CFAttributedStringGetBidiLevelsAndResolvedDirections(CFAttributedStringRef, CFRange, int8_t, uint8_t *, uint8_t *);

ENCORE_EXPORT bool CFAttributedStringGetStatisticalWritingDirections(CFAttributedStringRef string, CFRange range,
                                                                     int8_t baseDirection, uint8_t *bidiLevels,
                                                                     uint8_t *baseDirections) {
    return CFAttributedStringGetBidiLevelsAndResolvedDirections(string, range, baseDirection, bidiLevels, baseDirections);
}

// ---------------------------------------------------------------------------------------------
// CTAdaptiveImageGlyph (CoreText) and NSAdaptiveImageGlyph (UIFoundation): the Genmoji image
// container (HEIC with several strikes). Only the content, identifier, description and image
// access that SwiftUI/AttributedString use; no daemon, no document formats.
// ---------------------------------------------------------------------------------------------
@interface CTAdaptiveImageGlyph : NSObject <NSCopying, NSSecureCoding>
@property (readonly, copy) NSData *imageContent;
@property (readonly, copy) NSString *contentIdentifier;
@property (readonly, copy) NSString *contentDescription;
@property (readonly) NSArray *strikes;
+ (id)contentType;
- (instancetype)initWithImageContent:(NSData *)content;
- (instancetype)initWithContentIdentifier:(NSString *)identifier;
- (CGImageRef)imageForProposedSize:(CGSize)size scaleFactor:(CGFloat)scale imageOffset:(CGPoint *)offset imageSize:(CGSize *)imageSize;
- (CGImageRef)imageForPointSize:(CGFloat)size scaleFactor:(CGFloat)scale imageOffset:(CGPoint *)offset imageSize:(CGSize *)imageSize;
@end

static NSMapTable<NSString *, CTAdaptiveImageGlyph *> *EncoreGlyphCache(void) {
    static NSMapTable *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ cache = [NSMapTable strongToWeakObjectsMapTable]; });
    return cache;
}

static NSString *EncoreIdentifierForContent(NSData *content) {
    unsigned char md[CC_MD5_DIGEST_LENGTH];
    CC_MD5(content.bytes, (CC_LONG)content.length, md);
    return [NSString stringWithFormat:@"%02X%02X%02X%02X-%02X%02X-%02X%02X-%02X%02X-%02X%02X%02X%02X%02X%02X", md[0], md[1], md[2], md[3],
                                      md[4], md[5], md[6], md[7], md[8], md[9], md[10], md[11], md[12], md[13], md[14], md[15]];
}

@implementation CTAdaptiveImageGlyph {
    NSData *_imageContent;
    NSString *_contentIdentifier;
    NSString *_contentDescription;
}
+ (BOOL)supportsSecureCoding { return YES; }
+ (id)contentType { return [NSClassFromString(@"UTType") performSelector:NSSelectorFromString(@"typeWithIdentifier:") withObject:@"public.heic"]; }
+ (BOOL)prefersEmojiImageTextAttachment { return NO; }
+ (BOOL)prefersTextAttachment { return NO; }
+ (BOOL)_readsAdaptiveImageGlyphFromDocumentFormats { return NO; }
+ (void)flushInstanceCache { [EncoreGlyphCache() removeAllObjects]; }
+ (void)setPrefersEmojiImageTextAttachment:(BOOL)v {}
+ (void)setPrefersTextAttachment:(BOOL)v {}
- (instancetype)initWithImageContent:(NSData *)content {
    if (!content.length) return nil;
    if ((self = [super init])) {
        _imageContent = [content copy];
        _contentIdentifier = EncoreIdentifierForContent(content);
        _contentDescription = @"";
        @synchronized (EncoreGlyphCache()) { [EncoreGlyphCache() setObject:self forKey:_contentIdentifier]; }
    }
    return self;
}
- (instancetype)initWithContentIdentifier:(NSString *)identifier {
    CTAdaptiveImageGlyph *glyph;
    @synchronized (EncoreGlyphCache()) { glyph = [EncoreGlyphCache() objectForKey:identifier]; }
    return glyph;
}
- (instancetype)initWithCoder:(NSCoder *)coder {
    NSData *data = [coder decodeObjectOfClass:[NSData class] forKey:@"imageContent"];
    return [self initWithImageContent:data];
}
- (void)encodeWithCoder:(NSCoder *)coder { [coder encodeObject:_imageContent forKey:@"imageContent"]; }
- (id)copyWithZone:(NSZone *)zone { return self; }
- (NSData *)imageContent { return _imageContent; }
- (NSString *)contentIdentifier { return _contentIdentifier; }
- (NSString *)contentDescription { return _contentDescription; }
- (NSArray *)strikes { return @[]; }
- (BOOL)isEqual:(id)other { return other == self || ([other isKindOfClass:[CTAdaptiveImageGlyph class]] && [_imageContent isEqual:[other imageContent]]); }
- (NSUInteger)hash { return _imageContent.hash; }

// Picks the smallest strike that covers the proposed pixel size, else the largest one.
- (CGImageRef)imageForProposedSize:(CGSize)size scaleFactor:(CGFloat)scale imageOffset:(CGPoint *)offset imageSize:(CGSize *)imageSize {
    if (offset) *offset = CGPointZero;
    if (imageSize) *imageSize = CGSizeZero;
    CGImageSourceRef source = CGImageSourceCreateWithData((__bridge CFDataRef)_imageContent, NULL);
    if (!source) return NULL;
    size_t count = CGImageSourceGetCount(source), best = 0;
    CGFloat bestWidth = 0, wanted = size.width * (scale > 0 ? scale : 1);
    for (size_t i = 0; i < count; i++) {
        CFDictionaryRef props = CGImageSourceCopyPropertiesAtIndex(source, i, NULL);
        CGFloat w = 0;
        if (props) { CFNumberRef n = CFDictionaryGetValue(props, kCGImagePropertyPixelWidth); if (n) CFNumberGetValue(n, kCFNumberCGFloatType, &w); CFRelease(props); }
        BOOL covers = w >= wanted, bestCovers = bestWidth >= wanted;
        if (i == 0 || (covers && (!bestCovers || w < bestWidth)) || (!covers && !bestCovers && w > bestWidth)) { best = i; bestWidth = w; }
    }
    CGImageRef image = CGImageSourceCreateImageAtIndex(source, best, NULL);
    CFRelease(source);
    if (!image) return NULL;
    if (imageSize) *imageSize = CGSizeMake(CGImageGetWidth(image) / (scale > 0 ? scale : 1), CGImageGetHeight(image) / (scale > 0 ? scale : 1));
    return (CGImageRef)CFAutorelease(image);
}
- (CGImageRef)imageForPointSize:(CGFloat)size scaleFactor:(CGFloat)scale imageOffset:(CGPoint *)offset imageSize:(CGSize *)imageSize {
    return [self imageForProposedSize:CGSizeMake(size, size) scaleFactor:scale imageOffset:offset imageSize:imageSize];
}
@end

// Swift side: AttributedString.AdaptiveImageGlyph._adaptiveImageGlyph(convertingFrom:) is an
// extension on the ObjC class CTAdaptiveImageGlyph in module CoreText. It is emitted here with the
// exact Swift symbol and calling convention (self metatype in the context register, the Swift struct
// by address) and forwards to a Swift helper in shims/modern/swift/CoreText.
extern void *encore_ct_make_glyph(const void *glyph);

SWIFTCC __attribute__((visibility("default"), used)) void *EncoreCTAdaptiveImageGlyphConvert(const void *glyph, SWIFT_SELF void *selfMetatype)
    __asm__("_$sSo20CTAdaptiveImageGlyphC8CoreTextE09_adaptivebC014convertingFromAB10Foundation16AttributedStringVACE08AdaptivebC0V_tFZ");
SWIFTCC void *EncoreCTAdaptiveImageGlyphConvert(const void *glyph, SWIFT_SELF void *selfMetatype) {
    (void)selfMetatype;
    return encore_ct_make_glyph(glyph);
}

@interface NSAdaptiveImageGlyph : NSObject <NSCopying, NSSecureCoding>
@property (readonly) CTAdaptiveImageGlyph *_CTAdaptiveImageGlyph;
@property (readonly) NSData *imageContent;
@property (readonly) NSString *contentIdentifier;
@property (readonly, copy) NSString *contentDescription;
@property (readonly) NSArray *strikes;
@property (readonly) id nominalTextAttachment;
+ (id)contentType;
+ (id)contentTypeUTI;
+ (id)contentTypeIdentifier;
- (instancetype)initWithImageContent:(NSData *)content;
- (instancetype)initWithCTAdaptiveImageGlyph:(CTAdaptiveImageGlyph *)glyph;
- (instancetype)initWithContentIdentifier:(NSString *)identifier;
@end

@implementation NSAdaptiveImageGlyph {
    CTAdaptiveImageGlyph *_glyph;
    id _attachment;
}
+ (BOOL)supportsSecureCoding { return YES; }
+ (id)contentType { return [CTAdaptiveImageGlyph contentType]; }
+ (id)contentTypeUTI { return @"public.heic"; }
+ (id)contentTypeIdentifier { return @"public.heic"; }
+ (BOOL)prefersEmojiImageTextAttachment { return NO; }
+ (BOOL)prefersTextAttachment { return NO; }
+ (BOOL)_readsAdaptiveImageGlyphFromDocumentFormats { return NO; }
+ (void)flushInstanceCache { [CTAdaptiveImageGlyph flushInstanceCache]; }
+ (void)setPrefersEmojiImageTextAttachment:(BOOL)v {}
+ (void)setPrefersTextAttachment:(BOOL)v {}
- (instancetype)initWithImageContent:(NSData *)content {
    CTAdaptiveImageGlyph *glyph = [[CTAdaptiveImageGlyph alloc] initWithImageContent:content];
    return glyph ? [self initWithCTAdaptiveImageGlyph:glyph] : nil;
}
- (instancetype)initWithCTAdaptiveImageGlyph:(CTAdaptiveImageGlyph *)glyph {
    if (!glyph) return nil;
    if ((self = [super init])) _glyph = glyph;
    return self;
}
- (instancetype)initWithContentIdentifier:(NSString *)identifier {
    CTAdaptiveImageGlyph *glyph = [[CTAdaptiveImageGlyph alloc] initWithContentIdentifier:identifier];
    return glyph ? [self initWithCTAdaptiveImageGlyph:glyph] : nil;
}
- (instancetype)initWithCoder:(NSCoder *)coder {
    return [self initWithImageContent:[coder decodeObjectOfClass:[NSData class] forKey:@"imageContent"]];
}
- (void)encodeWithCoder:(NSCoder *)coder { [coder encodeObject:_glyph.imageContent forKey:@"imageContent"]; }
- (id)copyWithZone:(NSZone *)zone { return self; }
- (CTAdaptiveImageGlyph *)_CTAdaptiveImageGlyph { return _glyph; }
- (NSData *)imageContent { return _glyph.imageContent; }
- (NSString *)contentIdentifier { return _glyph.contentIdentifier; }
- (NSString *)contentDescription { return _glyph.contentDescription; }
- (NSArray *)strikes { return _glyph.strikes; }
- (id)nominalTextAttachment {
    if (_attachment) return _attachment;
    Class attachmentClass = NSClassFromString(@"NSTextAttachment"), imageClass = NSClassFromString(@"UIImage");
    if (!attachmentClass || !imageClass) return nil;
    id image = [imageClass performSelector:NSSelectorFromString(@"imageWithData:") withObject:_glyph.imageContent];
    if (!image) return nil;
    id attachment = [[attachmentClass alloc] init];
    [attachment setValue:image forKey:@"image"];
    return _attachment = attachment;
}
- (CGImageRef)imageForProposedSize:(CGSize)size scaleFactor:(CGFloat)scale imageOffset:(CGPoint *)offset imageSize:(CGSize *)imageSize {
    return [_glyph imageForProposedSize:size scaleFactor:scale imageOffset:offset imageSize:imageSize];
}
- (CGImageRef)imageForPointSize:(CGFloat)size scaleFactor:(CGFloat)scale imageOffset:(CGPoint *)offset imageSize:(CGSize *)imageSize {
    return [_glyph imageForPointSize:size scaleFactor:scale imageOffset:offset imageSize:imageSize];
}
- (BOOL)isEqual:(id)other { return other == self || ([other isKindOfClass:[NSAdaptiveImageGlyph class]] && [_glyph isEqual:[other _CTAdaptiveImageGlyph]]); }
- (NSUInteger)hash { return _glyph.hash; }
@end

// ---------------------------------------------------------------------------------------------
// TextKit 2: iOS 16 keeps glyph arrays for simple lines and leaves -[NSTextLineFragment lineRef] NULL. SwiftUI 27
// reads a line's runs from that CTLine (Text.Layout), so text drawn by a TextRenderer came out empty.
// ---------------------------------------------------------------------------------------------
static CTLineRef (*EncoreLineRefOriginal)(id, SEL);

static CTLineRef EncoreLineRef(id fragment, SEL selector) {
    CTLineRef line = EncoreLineRefOriginal(fragment, selector);
    if (line) return line;
    static const void *key = &key;
    id made = objc_getAssociatedObject(fragment, key);
    if (made) return (__bridge CTLineRef)made;
    NSAttributedString *string = ((id (*)(id, SEL))objc_msgSend)(fragment, sel_registerName("attributedString"));
    NSRange range = ((NSRange (*)(id, SEL))objc_msgSend)(fragment, sel_registerName("characterRange"));
    if (!range.length || NSMaxRange(range) > string.length) return NULL;
    // A typesetter over the whole string keeps the line's string indices those of the paragraph, as TextKit's do.
    CTTypesetterRef typesetter = CTTypesetterCreateWithAttributedString((__bridge CFAttributedStringRef)string);
    if (!typesetter) return NULL;
    made = CFBridgingRelease(CTTypesetterCreateLine(typesetter, CFRangeMake(range.location, range.length)));
    CFRelease(typesetter);
    objc_setAssociatedObject(fragment, key, made, OBJC_ASSOCIATION_RETAIN);
    return (__bridge CTLineRef)made;
}

__attribute__((constructor)) static void EncoreInstallLineRef(void) {
    Class fragment = NSClassFromString(@"NSTextLineFragment");
    Method method = fragment ? class_getInstanceMethod(fragment, sel_registerName("lineRef")) : NULL;
    if (method) EncoreLineRefOriginal = (void *)method_setImplementation(method, (IMP)EncoreLineRef);
}
