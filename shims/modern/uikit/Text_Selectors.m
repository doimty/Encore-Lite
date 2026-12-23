// TextKit 2 / text-input SPI selectors that SwiftUI 27's text views and text renderer send to UIKit
// and UIFoundation objects, but iOS 16 does not implement (checked against the iOS 16 dyld cache).
// Each is added only when the class exists and does not already respond, with neutral behaviour.
// Not importing UIKit headers here: all targets are looked up by name at runtime.
#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <objc/runtime.h>
#import <objc/message.h>

// intelligenceCursorEnabled / preferKeyboardInput (UITextInputTraits_Private): plain stored flags.
static const void *kEncoreIntelligenceCursorKey = &kEncoreIntelligenceCursorKey;
static const void *kEncorePreferKeyboardKey = &kEncorePreferKeyboardKey;
static const void *kEncoreRequiresCTLineRefKey = &kEncoreRequiresCTLineRefKey;
static const void *kEncoreOverridesProviderKey = &kEncoreOverridesProviderKey;

static BOOL encoreGetIntelligenceCursor(id self, SEL _cmd) {
    return [objc_getAssociatedObject(self, kEncoreIntelligenceCursorKey) boolValue];
}
static void encoreSetIntelligenceCursor(id self, SEL _cmd, BOOL value) {
    objc_setAssociatedObject(self, kEncoreIntelligenceCursorKey, @(value), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
static BOOL encoreGetPreferKeyboard(id self, SEL _cmd) {
    return [objc_getAssociatedObject(self, kEncorePreferKeyboardKey) boolValue];
}
static void encoreSetPreferKeyboard(id self, SEL _cmd, BOOL value) {
    objc_setAssociatedObject(self, kEncorePreferKeyboardKey, @(value), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

// -[NSTextLayoutManager requiresCTLineRef] / -[NSCoreTypesetter requiresCTLineRef]
static BOOL encoreGetRequiresCTLineRef(id self, SEL _cmd) {
    return [objc_getAssociatedObject(self, kEncoreRequiresCTLineRefKey) boolValue];
}
static void encoreSetRequiresCTLineRef(id self, SEL _cmd, BOOL value) {
    objc_setAssociatedObject(self, kEncoreRequiresCTLineRefKey, @(value), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

// -[NSTextLineFragment _renderingAttributeOverridesProvider] (copied block property).
static id encoreGetOverridesProvider(id self, SEL _cmd) {
    return objc_getAssociatedObject(self, kEncoreOverridesProviderKey);
}
static void encoreSetOverridesProvider(id self, SEL _cmd, id provider) {
    objc_setAssociatedObject(self, kEncoreOverridesProviderKey, provider, OBJC_ASSOCIATION_COPY_NONATOMIC);
}

// -[UITextView _willDrawContentOfSurface:withBlock:]: iOS 27 sets up the trait/theme
// environment of the view around the block; with no such environment the block just runs.
static void encoreWillDrawContentOfSurface(id self, SEL _cmd, id surface, void (^block)(void)) {
    if (block) block();
}

// -[UITextView _setNeedsFrameUpdateForCustomRendering]: custom-rendering attachments are not
// supported, so there is no frame update to schedule.
static void encoreNothing(id self, SEL _cmd) {}

// -[NSTextLayoutFragment layoutFragmentWithKeyframe:]: iOS 27 returns a copy of the fragment
// positioned at the keyframe (animation); without it the fragment itself is the best answer.
static id encoreLayoutFragmentWithKeyframe(id self, SEL _cmd, id keyframe) {
    return self;
}

// -[NSTextAttachment _showWithBounds:attributes:runRange:textLayoutFragment:inContext:]:
// custom attachment drawing; draws nothing.
static void encoreAttachmentShow(id self, SEL _cmd, CGRect bounds, CFDictionaryRef attributes, NSRange runRange,
                                 id fragment, CGContextRef context) {}

// -[UITextView/UITextInputController _attributesForApplyingFormattingModification:withAttributes:
// paragraphStyle:forTypingAttributes:]: rich text editor formatting; leaves the attributes unchanged.
static id encoreAttributesForFormatting(id self, SEL _cmd, const void *modification, id attributes, id paragraphStyle,
                                        BOOL forTypingAttributes) {
    return attributes;
}

static void encoreAddMethod(const char *className, const char *selectorName, IMP imp, const char *types) {
    Class cls = objc_getClass(className);
    SEL selector = sel_registerName(selectorName);
    if (!cls || class_getInstanceMethod(cls, selector)) return;
    class_addMethod(cls, selector, imp, types);
}

// Use the native paragraph storage so copies and text layout see the same alignment.
static NSInteger encoreNativeAlignment(id self, SEL _cmd) {
    return ((NSInteger (*)(id, SEL))objc_msgSend)(self, sel_registerName("alignment"));
}
static void encoreSetNativeAlignment(id self, SEL _cmd, NSInteger value) {
    ((void (*)(id, SEL, NSInteger))objc_msgSend)(self, sel_registerName("setAlignment:"), value);
}

// SwiftUI requests left/right/center as 2/3/4 in the newer paragraph API.
// UIKit on iOS 16 uses NSTextAlignmentLeft/Center/Right = 0/1/2.
static NSInteger encoreHorizontalAlignment(id self, SEL _cmd) {
    switch (encoreNativeAlignment(self, _cmd)) {
        case 0: return 2;
        case 1: return 4;
        case 2: return 3;
        default: return 0;
    }
}
static void encoreSetHorizontalAlignment(id self, SEL _cmd, NSInteger value) {
    switch (value) {
        case 2: encoreSetNativeAlignment(self, _cmd, 0); break;
        case 3: encoreSetNativeAlignment(self, _cmd, 2); break;
        case 4: encoreSetNativeAlignment(self, _cmd, 1); break;
        default: encoreSetNativeAlignment(self, _cmd, 4); break;
    }
}

// iOS 16 encodes justification in NSTextAlignment (3), without a separate flag.
static const char encoreUnjustifiedAlignment;
static BOOL encoreFullyJustified(id self, SEL _cmd) {
    return encoreNativeAlignment(self, _cmd) == 3;
}
static void encoreSetFullyJustified(id self, SEL _cmd, BOOL enabled) {
    NSInteger current = encoreNativeAlignment(self, _cmd);
    if (enabled && current != 3) {
        objc_setAssociatedObject(self, &encoreUnjustifiedAlignment, @(current), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        encoreSetNativeAlignment(self, _cmd, 3);
    } else if (!enabled && current == 3) {
        NSNumber *previous = objc_getAssociatedObject(self, &encoreUnjustifiedAlignment);
        encoreSetNativeAlignment(self, _cmd, previous ? previous.integerValue : 4);
    }
}

// TextKit on iOS 16 lacks the last-line option. Preserve it for callers.
static const char encoreSpansAllLinesKey;
static BOOL encoreSpansAllLines(id self, SEL _cmd) {
    return [objc_getAssociatedObject(self, &encoreSpansAllLinesKey) boolValue];
}
static void encoreSetSpansAllLines(id self, SEL _cmd, BOOL value) {
    objc_setAssociatedObject(self, &encoreSpansAllLinesKey, @(value), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

// Preserve the alternate mode without overriding the primary line break mode.
static const char encoreSecondaryBreakKey;
static NSInteger encoreSecondaryBreak(id self, SEL _cmd) {
    NSNumber *mode = objc_getAssociatedObject(self, &encoreSecondaryBreakKey);
    return mode ? mode.integerValue : ((NSInteger (*)(id, SEL))objc_msgSend)(self, sel_registerName("lineBreakMode"));
}
static void encoreSetSecondaryBreak(id self, SEL _cmd, NSInteger mode) {
    objc_setAssociatedObject(self, &encoreSecondaryBreakKey, @(mode), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

// Older drawing contexts may only expose a single truncated range.
static BOOL encoreHasTruncatedRanges(id self, SEL _cmd) {
    SEL range = sel_registerName("truncatedRange");
    if (![self respondsToSelector:range]) return NO;
    NSRange result = ((NSRange (*)(id, SEL))objc_msgSend)(self, range);
    return result.location != NSNotFound && result.length != 0;
}

__attribute__((constructor))
static void encoreInstallTextSelectors(void) {
    encoreAddMethod("NSStringDrawingContext", "hasTruncatedRanges", (IMP)encoreHasTruncatedRanges, "B@:");
    encoreAddMethod("NSParagraphStyle", "secondaryLineBreakMode", (IMP)encoreSecondaryBreak, "q@:");
    encoreAddMethod("NSMutableParagraphStyle", "setSecondaryLineBreakMode:", (IMP)encoreSetSecondaryBreak, "v@:q");
    encoreAddMethod("NSParagraphStyle", "spansAllLines", (IMP)encoreSpansAllLines, "B@:");
    encoreAddMethod("NSMutableParagraphStyle", "setSpansAllLines:", (IMP)encoreSetSpansAllLines, "v@:B");
    encoreAddMethod("NSParagraphStyle", "isFullyJustified", (IMP)encoreFullyJustified, "B@:");
    encoreAddMethod("NSParagraphStyle", "fullyJustified", (IMP)encoreFullyJustified, "B@:");
    encoreAddMethod("NSMutableParagraphStyle", "setFullyJustified:", (IMP)encoreSetFullyJustified, "v@:B");
    encoreAddMethod("NSParagraphStyle", "horizontalAlignment", (IMP)encoreHorizontalAlignment, "q@:");
    encoreAddMethod("NSMutableParagraphStyle", "setHorizontalAlignment:", (IMP)encoreSetHorizontalAlignment, "v@:q");
    static const char *const kTraitClasses[] = {
        "UITextField", "UISearchBar", "UIFieldEditor", "UIDefaultKeyboardInput", "UITextView", "UITextInputController",
    };
    for (size_t i = 0; i < sizeof kTraitClasses / sizeof *kTraitClasses; i++) {
        encoreAddMethod(kTraitClasses[i], "intelligenceCursorEnabled", (IMP)encoreGetIntelligenceCursor, "B@:");
        encoreAddMethod(kTraitClasses[i], "setIntelligenceCursorEnabled:", (IMP)encoreSetIntelligenceCursor, "v@:B");
        encoreAddMethod(kTraitClasses[i], "preferKeyboardInput", (IMP)encoreGetPreferKeyboard, "B@:");
        encoreAddMethod(kTraitClasses[i], "setPreferKeyboardInput:", (IMP)encoreSetPreferKeyboard, "v@:B");
    }

    encoreAddMethod("UITextView", "_willDrawContentOfSurface:withBlock:", (IMP)encoreWillDrawContentOfSurface, "v@:@@?");
    encoreAddMethod("UITextView", "_setNeedsFrameUpdateForCustomRendering", (IMP)encoreNothing, "v@:");

    static const char *const kFormattingClasses[] = {"UITextView", "UITextInputController"};
    for (size_t i = 0; i < sizeof kFormattingClasses / sizeof *kFormattingClasses; i++)
        encoreAddMethod(kFormattingClasses[i],
                        "_attributesForApplyingFormattingModification:withAttributes:paragraphStyle:forTypingAttributes:",
                        (IMP)encoreAttributesForFormatting, "@@:^v@@B");

    encoreAddMethod("NSTextLayoutFragment", "layoutFragmentWithKeyframe:", (IMP)encoreLayoutFragmentWithKeyframe, "@@:@");
    encoreAddMethod("NSTextLineFragment", "_renderingAttributeOverridesProvider", (IMP)encoreGetOverridesProvider, "@?@:");
    encoreAddMethod("NSTextLineFragment", "set_renderingAttributeOverridesProvider:", (IMP)encoreSetOverridesProvider, "v@:@?");
    encoreAddMethod("NSTextAttachment", "_showWithBounds:attributes:runRange:textLayoutFragment:inContext:",
                    (IMP)encoreAttachmentShow, "v@:{CGRect={CGPoint=dd}{CGSize=dd}}^{__CFDictionary=}{_NSRange=QQ}@^{CGContext=}");

    static const char *const kCTLineClasses[] = {"NSTextLayoutManager", "NSCoreTypesetter"};
    for (size_t i = 0; i < sizeof kCTLineClasses / sizeof *kCTLineClasses; i++) {
        encoreAddMethod(kCTLineClasses[i], "setRequiresCTLineRef:", (IMP)encoreSetRequiresCTLineRef, "v@:B");
        encoreAddMethod(kCTLineClasses[i], "requiresCTLineRef", (IMP)encoreGetRequiresCTLineRef, "B@:");
    }
}
