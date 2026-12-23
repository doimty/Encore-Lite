// The Objective-C UITrait... classes of iOS 17 (the Swift structs of the same names are in shims/trait-storage).
// Apps pass these to -registerForTraitChanges:... and to -valueForNSIntegerTrait:.
#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <objc/message.h>
#import <objc/runtime.h>

@interface EncoreSystemTrait : NSObject
+ (NSString *)encoreKey;     // the UITraitCollection property that holds the value
@end

static NSInteger (*gOriginalInteger)(id, SEL, id);
static CGFloat (*gOriginalFloat)(id, SEL, id);
static id (*gOriginalObject)(id, SEL, id);

static id traitValue(id collection, id trait) {
    if (!object_isClass(trait) || class_getSuperclass(trait) != EncoreSystemTrait.class) return nil;
    NSString *key = [trait encoreKey];
    if (![collection respondsToSelector:NSSelectorFromString(key)]) return nil;
    return [collection valueForKey:key];
}

static BOOL isSystemTrait(id trait) {
    return object_isClass(trait) && class_getSuperclass(trait) == EncoreSystemTrait.class;
}

static NSInteger integerForTrait(id self, SEL _cmd, id trait) {
    if (isSystemTrait(trait)) {
        id value = traitValue(self, trait);
        return value ? [value integerValue] : [[trait valueForKey:@"defaultValue"] integerValue];
    }
    return gOriginalInteger ? gOriginalInteger(self, _cmd, trait) : 0;
}

static CGFloat floatForTrait(id self, SEL _cmd, id trait) {
    if (isSystemTrait(trait)) return [traitValue(self, trait) doubleValue];
    return gOriginalFloat ? gOriginalFloat(self, _cmd, trait) : 0;
}

static id objectForSystemTrait(id self, SEL _cmd, id trait) {
    if (isSystemTrait(trait)) return traitValue(self, trait);
    return gOriginalObject ? gOriginalObject(self, _cmd, trait) : nil;
}

static IMP replace(Class cls, const char *name, IMP imp, const char *types) {
    SEL sel = sel_registerName(name);
    Method method = class_getInstanceMethod(cls, sel);
    IMP original = method ? method_getImplementation(method) : NULL;
    class_replaceMethod(cls, sel, imp, types);
    return original;
}

@implementation EncoreSystemTrait
+ (NSString *)encoreKey { return @""; }
+ (NSString *)identifier { return NSStringFromClass(self); }
+ (NSString *)name { return NSStringFromClass(self); }
+ (BOOL)affectsColorAppearance { return NO; }
// Installed on first use of a trait class, which is after the neutral stand-ins of UIKitSelectors.m.
+ (void)initialize {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        Class traits = objc_getClass("UITraitCollection");
        if (!traits) return;
        gOriginalInteger = (void *)replace(traits, "valueForNSIntegerTrait:", (IMP)integerForTrait, "q@:@");
        gOriginalFloat = (void *)replace(traits, "valueForCGFloatTrait:", (IMP)floatForTrait, "d@:@");
        gOriginalObject = (void *)replace(traits, "objectForTrait:", (IMP)objectForSystemTrait, "@@:@");
    });
}
@end

#define TRAIT(Name, key, Type, fallback, color)                                  \
    __attribute__((visibility("default"))) @interface Name : EncoreSystemTrait @end \
    @implementation Name                                                         \
    + (NSString *)encoreKey { return @key; }                                     \
    + (Type)defaultValue { return fallback; }                                    \
    + (BOOL)affectsColorAppearance { return color; }                             \
    @end

TRAIT(UITraitUserInterfaceIdiom, "userInterfaceIdiom", NSInteger, -1, NO)
TRAIT(UITraitUserInterfaceStyle, "userInterfaceStyle", NSInteger, 0, YES)
TRAIT(UITraitLayoutDirection, "layoutDirection", NSInteger, -1, NO)
TRAIT(UITraitDisplayScale, "displayScale", CGFloat, 0, NO)
TRAIT(UITraitHorizontalSizeClass, "horizontalSizeClass", NSInteger, 0, NO)
TRAIT(UITraitVerticalSizeClass, "verticalSizeClass", NSInteger, 0, NO)
TRAIT(UITraitForceTouchCapability, "forceTouchCapability", NSInteger, 0, NO)
TRAIT(UITraitPreferredContentSizeCategory, "preferredContentSizeCategory", NSString *,
      @"_UICTContentSizeCategoryUnspecified", NO)
TRAIT(UITraitDisplayGamut, "displayGamut", NSInteger, -1, NO)
TRAIT(UITraitAccessibilityContrast, "accessibilityContrast", NSInteger, -1, YES)
TRAIT(UITraitUserInterfaceLevel, "userInterfaceLevel", NSInteger, -1, YES)
TRAIT(UITraitLegibilityWeight, "legibilityWeight", NSInteger, -1, NO)
TRAIT(UITraitActiveAppearance, "activeAppearance", NSInteger, -1, NO)
TRAIT(UITraitToolbarItemPresentationSize, "toolbarItemPresentationSize", NSInteger, -1, NO)
TRAIT(UITraitImageDynamicRange, "imageDynamicRange", NSInteger, -1, NO)
TRAIT(UITraitSceneCaptureState, "sceneCaptureState", NSInteger, -1, NO)
TRAIT(UITraitListEnvironment, "listEnvironment", NSInteger, 0, NO)
TRAIT(UITraitTypesettingLanguage, "typesettingLanguage", NSString *, nil, NO)
