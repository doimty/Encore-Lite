// Data constants of UIKit 27 that iOS 16 lacks (scene, menu, text formatting, accessibility, bar button items).
// Types and values were read from UIKitCore 27: strings are NSString * (CFStringRef is the same object), the
// accessibility trait is a 64-bit mask (UIAccessibilityTraits), bar button visibility priorities are NSInteger.
#include <CoreFoundation/CoreFoundation.h>
#include <stdint.h>

#define EXPORT __attribute__((visibility("default")))

EXPORT const CFStringRef UIAccessibilityCustomActionCategoryEdit = CFSTR("UIAccessibilityCustomActionCategoryEdit");
EXPORT const uint64_t UIAccessibilityTraitToggleButton = 0x0020000000000000ULL;

EXPORT const CFStringRef UIApplicationSystemPrefersReducedResourceUsageDidChangeNotification =
    CFSTR("UIApplicationSystemPrefersReducedResourceUsageDidChangeNotification");

EXPORT const long UIBarButtonItemVisibilityPriorityStandard = 0;
EXPORT const long UIBarButtonItemVisibilityPriorityLow = -250;
EXPORT const long UIBarButtonItemVisibilityPriorityHigh = 250;

EXPORT const CFStringRef UIDocumentCreationIntentDefault = CFSTR("UIDocumentCreationIntentDefault");
EXPORT const CFStringRef _UIDocumentCreationIntentPasteboard = CFSTR("UIDocumentCreationIntentPasteboard");

EXPORT const CFStringRef UIMenuAutoFill = CFSTR("com.apple.menu.autofill");
EXPORT const CFStringRef UIMenuFindPanel = CFSTR("com.apple.menu.find-panel");
EXPORT const CFStringRef UIMenuNewItem = CFSTR("com.apple.menu.new-item");

// The component keys' values do not end in "Key" in UIKitCore 27.
EXPORT const CFStringRef UITextFormattingViewControllerFontAttributesBoldComponentKey =
    CFSTR("UITextFormattingViewControllerFontAttributesBoldComponent");
EXPORT const CFStringRef UITextFormattingViewControllerFontAttributesItalicComponentKey =
    CFSTR("UITextFormattingViewControllerFontAttributesItalicComponent");
EXPORT const CFStringRef UITextFormattingViewControllerFontAttributesStrikethroughComponentKey =
    CFSTR("UITextFormattingViewControllerFontAttributesStrikethroughComponent");
EXPORT const CFStringRef UITextFormattingViewControllerFontAttributesUnderlineComponentKey =
    CFSTR("UITextFormattingViewControllerFontAttributesUnderlineComponent");
EXPORT const CFStringRef UITextFormattingViewControllerFontPickerComponentKey =
    CFSTR("UITextFormattingViewControllerFontPickerComponent");
EXPORT const CFStringRef UITextFormattingViewControllerFontPointSizeComponentKey =
    CFSTR("UITextFormattingViewControllerFontPointSizeComponent");
EXPORT const CFStringRef UITextFormattingViewControllerLineHeightComponentKey =
    CFSTR("UITextFormattingViewControllerLineHeightComponent");
EXPORT const CFStringRef UITextFormattingViewControllerTextAlignmentAndJustificationComponentKey =
    CFSTR("UITextFormattingViewControllerTextAlignmentAndJustificationComponent");
EXPORT const CFStringRef UITextFormattingViewControllerTextColorComponentKey =
    CFSTR("UITextFormattingViewControllerTextColorComponent");

EXPORT const CFStringRef UITextInteractionNameSingleTap = CFSTR("UITextInteractionNameSingleTap");

EXPORT const CFStringRef UIWindowSceneSessionRoleAssistiveAccessApplication =
    CFSTR("UIWindowSceneSessionRoleAssistiveAccessApplication");

// UIKitCore 27 returns the _UIHitTestContext of the hit test in progress. iOS 16 never starts one with a
// context (nothing calls -_hitTestWithContext:), so there is none.
EXPORT void *_UICurrentHitTestContext(void) { return NULL; }
