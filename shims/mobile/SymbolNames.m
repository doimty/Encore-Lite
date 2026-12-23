// System symbols that newer iOS renamed (mic -> microphone, doc -> document, the arrow.trianglehead set, ...):
// iOS 16's catalog only has the old names, so an app asking for a new one draws nothing. Both UIKit and SwiftUI
// look system symbols up through CUICatalog; answer a failed lookup with the old name's glyph.
// iOS 27's own catalog cannot be used: iOS 16's CoreUI lists its names but cannot decode its glyphs.
#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <dlfcn.h>
#import <objc/runtime.h>

static const struct { const char *name, *older; } EncoreSymbolNames[] = {
#include "SymbolNames.inc"
};

static int EncoreSymbolCompare(const void *key, const void *entry) {
    return strcmp(key, *(const char *const *)entry);
}

// NULL for a name iOS 16 has, or one with no older equivalent.
const char *encore_older_symbol_name(const char *name) {
    const char *const *found = name ? bsearch(name, EncoreSymbolNames, sizeof EncoreSymbolNames / sizeof *EncoreSymbolNames,
                                              sizeof *EncoreSymbolNames, EncoreSymbolCompare) : NULL;
    return found ? found[1] : NULL;
}

static NSString *EncoreOlderSymbolName(NSString *name) {
    const char *older = [name isKindOfClass:NSString.class] ? encore_older_symbol_name(name.UTF8String) : NULL;
    return older ? @(older) : nil;
}

// -namedVectorGlyphWithName:scaleFactor:deviceIdiom:[layoutDirection:]glyphSize:glyphWeight:glyphPointSize:appearanceName:
static id (*EncoreGlyph)(id, SEL, NSString *, CGFloat, NSInteger, NSInteger, NSInteger, CGFloat, NSString *);
static id (*EncoreDirectedGlyph)(id, SEL, NSString *, CGFloat, NSInteger, NSUInteger, NSInteger, NSInteger, CGFloat, NSString *);
static id (*EncoreBaseGlyph)(id, SEL, NSString *);

static id EncoreGlyphNamed(id catalog, SEL selector, NSString *name, CGFloat scale, NSInteger idiom, NSInteger size,
                           NSInteger weight, CGFloat points, NSString *appearance) {
    id glyph = EncoreGlyph(catalog, selector, name, scale, idiom, size, weight, points, appearance);
    NSString *older = glyph ? nil : EncoreOlderSymbolName(name);
    return older ? EncoreGlyph(catalog, selector, older, scale, idiom, size, weight, points, appearance) : glyph;
}

static id EncoreDirectedGlyphNamed(id catalog, SEL selector, NSString *name, CGFloat scale, NSInteger idiom,
                                   NSUInteger direction, NSInteger size, NSInteger weight, CGFloat points, NSString *appearance) {
    id glyph = EncoreDirectedGlyph(catalog, selector, name, scale, idiom, direction, size, weight, points, appearance);
    NSString *older = glyph ? nil : EncoreOlderSymbolName(name);
    return older ? EncoreDirectedGlyph(catalog, selector, older, scale, idiom, direction, size, weight, points, appearance) : glyph;
}

static id EncoreBaseGlyphNamed(id catalog, SEL selector, NSString *name) {
    id glyph = EncoreBaseGlyph(catalog, selector, name);
    NSString *older = glyph ? nil : EncoreOlderSymbolName(name);
    return older ? EncoreBaseGlyph(catalog, selector, older) : glyph;
}

__attribute__((constructor)) static void EncoreInstallSymbolNames(void) {
    dlopen("/System/Library/PrivateFrameworks/CoreUI.framework/CoreUI", RTLD_LAZY);
    Class catalog = NSClassFromString(@"CUICatalog");
    Method method = catalog ? class_getInstanceMethod(catalog, sel_registerName(
        "namedVectorGlyphWithName:scaleFactor:deviceIdiom:glyphSize:glyphWeight:glyphPointSize:appearanceName:")) : NULL;
    if (method) EncoreGlyph = (void *)method_setImplementation(method, (IMP)EncoreGlyphNamed);
    method = catalog ? class_getInstanceMethod(catalog, sel_registerName(
        "namedVectorGlyphWithName:scaleFactor:deviceIdiom:layoutDirection:glyphSize:glyphWeight:glyphPointSize:appearanceName:")) : NULL;
    if (method) EncoreDirectedGlyph = (void *)method_setImplementation(method, (IMP)EncoreDirectedGlyphNamed);
    method = catalog ? class_getInstanceMethod(catalog, sel_registerName("_baseVectorGlyphForName:")) : NULL;
    if (method) EncoreBaseGlyph = (void *)method_setImplementation(method, (IMP)EncoreBaseGlyphNamed);
}
