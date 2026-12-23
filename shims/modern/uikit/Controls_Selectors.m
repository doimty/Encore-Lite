// Controls slice: selectors that SwiftUI 27 / apps send and iOS 16 lacks (a11y, menu, thread).
//
// Added only when the running iOS does not implement them (class_getInstanceMethod guard), so nothing
// iOS 16 implements is replaced. UIBarButtonItem isPaddingRemoved/setPaddingRemoved: are already added
// by shims/mobile/UIKitSelectors.m (generated table) and are deliberately not repeated here.
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import "Controls.h"

// ---- NSObject accessibility properties (iOS 17/18 additions) -------------------------------------
// Object-valued properties and the 35 block-valued `accessibility*Block` properties keep their value in an
// associated object. iOS 16 VoiceOver never consults them, which matches a plain stored property.

typedef struct { const char *getter, *setter; BOOL copies; } ControlsObjectProperty;

static const ControlsObjectProperty kControlsObjectProperties[] = {
    // Container / navigation element properties.
    {"automationElements", "setAutomationElements:", NO},
    {"accessibilityNextTextNavigationElement", "setAccessibilityNextTextNavigationElement:", NO},
    {"accessibilityPreviousTextNavigationElement", "setAccessibilityPreviousTextNavigationElement:", NO},
    {"accessibilityTextInputResponder", "setAccessibilityTextInputResponder:", NO},
    // Block properties (UIAccessibility.h, "AX*ReturnBlock").
    {"isAccessibilityElementBlock", "setIsAccessibilityElementBlock:", YES},
    {"accessibilityLabelBlock", "setAccessibilityLabelBlock:", YES},
    {"accessibilityValueBlock", "setAccessibilityValueBlock:", YES},
    {"accessibilityHintBlock", "setAccessibilityHintBlock:", YES},
    {"accessibilityTraitsBlock", "setAccessibilityTraitsBlock:", YES},
    {"accessibilityIdentifierBlock", "setAccessibilityIdentifierBlock:", YES},
    {"accessibilityHeaderElementsBlock", "setAccessibilityHeaderElementsBlock:", YES},
    {"accessibilityAttributedLabelBlock", "setAccessibilityAttributedLabelBlock:", YES},
    {"accessibilityAttributedHintBlock", "setAccessibilityAttributedHintBlock:", YES},
    {"accessibilityLanguageBlock", "setAccessibilityLanguageBlock:", YES},
    {"accessibilityTextualContextBlock", "setAccessibilityTextualContextBlock:", YES},
    {"accessibilityUserInputLabelsBlock", "setAccessibilityUserInputLabelsBlock:", YES},
    {"accessibilityAttributedUserInputLabelsBlock", "setAccessibilityAttributedUserInputLabelsBlock:", YES},
    {"accessibilityAttributedValueBlock", "setAccessibilityAttributedValueBlock:", YES},
    {"accessibilityElementsHiddenBlock", "setAccessibilityElementsHiddenBlock:", YES},
    {"accessibilityRespondsToUserInteractionBlock", "setAccessibilityRespondsToUserInteractionBlock:", YES},
    {"accessibilityViewIsModalBlock", "setAccessibilityViewIsModalBlock:", YES},
    {"accessibilityShouldGroupAccessibilityChildrenBlock", "setAccessibilityShouldGroupAccessibilityChildrenBlock:", YES},
    {"accessibilityExpandedStatusBlock", "setAccessibilityExpandedStatusBlock:", YES},
    {"accessibilityElementsBlock", "setAccessibilityElementsBlock:", YES},
    {"automationElementsBlock", "setAutomationElementsBlock:", YES},
    {"accessibilityContainerTypeBlock", "setAccessibilityContainerTypeBlock:", YES},
    {"accessibilityActivationPointBlock", "setAccessibilityActivationPointBlock:", YES},
    {"accessibilityFrameBlock", "setAccessibilityFrameBlock:", YES},
    {"accessibilityNavigationStyleBlock", "setAccessibilityNavigationStyleBlock:", YES},
    {"accessibilityPathBlock", "setAccessibilityPathBlock:", YES},
    {"accessibilityActivateBlock", "setAccessibilityActivateBlock:", YES},
    {"accessibilityIncrementBlock", "setAccessibilityIncrementBlock:", YES},
    {"accessibilityDecrementBlock", "setAccessibilityDecrementBlock:", YES},
    {"accessibilityPerformEscapeBlock", "setAccessibilityPerformEscapeBlock:", YES},
    {"accessibilityMagicTapBlock", "setAccessibilityMagicTapBlock:", YES},
    {"accessibilityCustomActionsBlock", "setAccessibilityCustomActionsBlock:", YES},
    {"accessibilityPreviousTextNavigationElementBlock", "setAccessibilityPreviousTextNavigationElementBlock:", YES},
    {"accessibilityNextTextNavigationElementBlock", "setAccessibilityNextTextNavigationElementBlock:", YES},
    {"accessibilityTextInputResponderBlock", "setAccessibilityTextInputResponderBlock:", YES},
};

// Integer-valued properties: UIAccessibilityExpandedStatus (0 = unsupported), UIAccessibilityDirectTouchOptions.
static const ControlsObjectProperty kControlsIntegerProperties[] = {
    {"accessibilityExpandedStatus", "setAccessibilityExpandedStatus:", NO},
    {"accessibilityDirectTouchOptions", "setAccessibilityDirectTouchOptions:", NO},
};

static BOOL controlsReturnsNo(id self, SEL _cmd, CGPoint point) { return NO; }

static void controlsAddObjectProperty(Class cls, const ControlsObjectProperty *p) {
    SEL getter = sel_registerName(p->getter), setter = sel_registerName(p->setter);
    // The selector itself is the association key (stable, unique per property, per receiver).
    const void *key = getter;
    objc_AssociationPolicy policy = p->copies ? OBJC_ASSOCIATION_COPY_NONATOMIC : OBJC_ASSOCIATION_RETAIN_NONATOMIC;
    if (!class_getInstanceMethod(cls, getter)) {
        class_addMethod(cls, getter, imp_implementationWithBlock(^id(id self) {
            return objc_getAssociatedObject(self, key);
        }), "@@:");
    }
    if (!class_getInstanceMethod(cls, setter)) {
        class_addMethod(cls, setter, imp_implementationWithBlock(^(id self, id value) {
            objc_setAssociatedObject(self, key, value, policy);
        }), "v@:@");
    }
}

static void controlsAddIntegerProperty(Class cls, const ControlsObjectProperty *p) {
    SEL getter = sel_registerName(p->getter), setter = sel_registerName(p->setter);
    const void *key = getter;
    if (!class_getInstanceMethod(cls, getter)) {
        class_addMethod(cls, getter, imp_implementationWithBlock(^NSInteger(id self) {
            return [objc_getAssociatedObject(self, key) integerValue];
        }), "q@:");
    }
    if (!class_getInstanceMethod(cls, setter)) {
        class_addMethod(cls, setter, imp_implementationWithBlock(^(id self, NSInteger value) {
            objc_setAssociatedObject(self, key, @(value), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }), "v@:q");
    }
}

// -[NSThread startAndReturnError:] (iOS 17): start the thread; the thread was already created, so there is no failure mode.
static BOOL controlsThreadStartAndReturnError(NSThread *self, SEL _cmd, NSError **error) {
    [self start];
    if (error) *error = nil;
    return YES;
}

// -[UIDeferredMenuElement _fulfillIfNecessaryWithInitialResponder:] (iOS 17 SPI): "resolve the provider now".
// iOS 16 resolves deferred elements when the menu is presented; there is nothing to do ahead of that.
static void controlsFulfillIfNecessary(id self, SEL _cmd, id responder) {}

// Pencil squeeze is unavailable on iOS 16. SwiftUI reads this even on phones.
static NSInteger controlsSqueezeAction(id self, SEL _cmd) { return 0; } // UIPencilPreferredActionIgnore

// The iOS 16 catalog selects the locale internally.
static id controlsSymbolInfo(id self, SEL _cmd, id name, BOOL allowsPrivate, id locale) {
    return ((id (*)(id, SEL, id, BOOL))objc_msgSend)(self, sel_registerName("infoForName:allowsPrivate:"), name, allowsPrivate);
}

__attribute__((constructor))
static void controlsInstallSelectors(void) {
    // Use the effective UIKit tint without changing the host view's adjustment mode.
    SEL tint = sel_registerName("_undimmedTintColor");
    if (!class_getInstanceMethod([UIView class], tint))
        class_addMethod([UIView class], tint, imp_implementationWithBlock(^UIColor *(UIView *view) {
            return view.tintColor;
        }), "@@:");

    SEL style = sel_registerName("_systemUserInterfaceStyle");
    if (!class_getInstanceMethod([UIWindowScene class], style))
        class_addMethod([UIWindowScene class], style, imp_implementationWithBlock(^NSInteger(UIWindowScene *scene) {
            return scene.screen.traitCollection.userInterfaceStyle;
        }), "q@:");

    static const ControlsObjectProperty searchVisibility = {
        "_searchBarVisibilityWhenScrolling", "_setSearchBarVisibilityWhenScrolling:", NO
    };
    controlsAddIntegerProperty([UINavigationItem class], &searchVisibility);

    static const ControlsObjectProperty largeTitle = {"_largeTitleView", "_setLargeTitleView:", NO};
    controlsAddObjectProperty([UINavigationItem class], &largeTitle);

    static const ControlsObjectProperty titleAlignment = {"titleAlignment", "setTitleAlignment:", NO};
    controlsAddIntegerProperty([UINavigationItem class], &titleAlignment);
    static const ControlsObjectProperty titles[] = {
        {"subtitle", "setSubtitle:", YES}, {"attributedSubtitle", "setAttributedSubtitle:", YES},
        {"subtitleView", "setSubtitleView:", NO}, {"largeTitle", "setLargeTitle:", YES},
        {"largeSubtitle", "setLargeSubtitle:", YES}
    };
    for (size_t i = 0; i < sizeof titles / sizeof *titles; ++i)
        controlsAddObjectProperty([UINavigationItem class], &titles[i]);

    Class symbols = objc_getClass("SFSSymbolAssetInfo");
    SEL info = sel_registerName("infoForName:allowsPrivate:locale:");
    if (symbols && class_getClassMethod(symbols, sel_registerName("infoForName:allowsPrivate:")) &&
        !class_getClassMethod(symbols, info))
        class_addMethod(object_getClass(symbols), info, (IMP)controlsSymbolInfo, "@@:@B@");

    Class pencil = objc_getClass("UIPencilInteraction");
    SEL squeeze = sel_registerName("preferredSqueezeAction");
    if (pencil && !class_getClassMethod(pencil, squeeze))
        class_addMethod(object_getClass(pencil), squeeze, (IMP)controlsSqueezeAction, "q@:");

    Class object = [NSObject class];
    for (size_t i = 0; i < sizeof kControlsObjectProperties / sizeof *kControlsObjectProperties; i++)
        controlsAddObjectProperty(object, &kControlsObjectProperties[i]);
    for (size_t i = 0; i < sizeof kControlsIntegerProperties / sizeof *kControlsIntegerProperties; i++)
        controlsAddIntegerProperty(object, &kControlsIntegerProperties[i]);
    // Zoom actions: "not handled" lets VoiceOver fall back to its default behaviour.
    SEL zoomIn = sel_registerName("accessibilityZoomInAtPoint:"), zoomOut = sel_registerName("accessibilityZoomOutAtPoint:");
    if (!class_getInstanceMethod(object, zoomIn)) class_addMethod(object, zoomIn, (IMP)controlsReturnsNo, "B@:{CGPoint=dd}");
    if (!class_getInstanceMethod(object, zoomOut)) class_addMethod(object, zoomOut, (IMP)controlsReturnsNo, "B@:{CGPoint=dd}");

    // Sidebar transitions are iPad-only; the tab bar is never in one on a phone.
    Class tabs = objc_getClass("UITabBarController");
    SEL sidebar = sel_registerName("_isInSidebarTransition");
    if (tabs && !class_getInstanceMethod(tabs, sidebar)) class_addMethod(tabs, sidebar, (IMP)controlsReturnsNo, "B@:");

    Class thread = objc_getClass("NSThread");
    SEL start = sel_registerName("startAndReturnError:");
    if (thread && !class_getInstanceMethod(thread, start))
        class_addMethod(thread, start, (IMP)controlsThreadStartAndReturnError, "B@:^@");

    Class deferred = objc_getClass("UIDeferredMenuElement");
    SEL fulfill = sel_registerName("_fulfillIfNecessaryWithInitialResponder:");
    if (deferred && !class_getInstanceMethod(deferred, fulfill))
        class_addMethod(deferred, fulfill, (IMP)controlsFulfillIfNecessary, "v@:@");
}
