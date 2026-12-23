// Methods added after iOS 16 that apps built for a later minimum send without checking (scripts/selector_risk.py).
// Those whose absence only loses an effect go to a responder that returns zero instead of raising; those where zero
// would hang an await or hand back a nil object the caller uses get an implementation on what iOS 16 has.
// respondsToSelector: stays NO for the forwarded ones, so code that does check behaves as before.
#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import <os/log.h>
#include <math.h>

static const char *const kSelectors[] = {
#include "AppSelectorGaps.inc"
};

__attribute__((naked)) static void zeroReply(void) {
    __asm__ volatile("mov x0, #0\n" "mov x1, #0\n" "movi d0, #0\n" "movi d1, #0\n" "movi d2, #0\n" "movi d3, #0\n"
                     "ret\n");
}

static Class gResponderClass;
static id gResponder;
static id (*gOriginal)(id, SEL, SEL);
static id (*gOriginalClass)(id, SEL, SEL);

static id forwardMissing(id self, SEL _cmd, SEL selector) {
    if (class_getInstanceMethod(gResponderClass, selector)) {
        os_log_error(OS_LOG_DEFAULT, "encore: missing method %{public}s on %{public}s", sel_getName(selector),
                     object_getClassName(self));
        return gResponder;
    }
    return gOriginal ? gOriginal(self, _cmd, selector) : nil;
}

static id forwardMissingClass(id self, SEL _cmd, SEL selector) {
    if (class_getInstanceMethod(gResponderClass, selector)) return gResponder;
    return gOriginalClass ? gOriginalClass(self, _cmd, selector) : nil;
}

// Adds a method only where the system has none. Classes of frameworks the process has not loaded are absent.
static void add(const char *className, const char *selector, id block, const char *types, BOOL onClass) {
    Class cls = objc_getClass(className);
    if (!cls) return;
    if (onClass) cls = object_getClass(cls);
    class_addMethod(cls, sel_registerName(selector), imp_implementationWithBlock(block), types);
}

static void installWebKit(void) {
    add("WKWebsiteDataStore", "dataStoreForIdentifier:", ^id(id cls, id identifier) {
        return ((id (*)(id, SEL))objc_msgSend)(cls, sel_registerName("defaultDataStore"));
    }, "@@:@", YES);
    add("WKWebsiteDataStore", "fetchAllDataStoreIdentifiers:", ^(id cls, void (^done)(NSArray *)) {
        dispatch_async(dispatch_get_main_queue(), ^{ done(@[]); });
    }, "v@:@?", YES);
    add("WKWebsiteDataStore", "removeDataStoreForIdentifier:completionHandler:", ^(id cls, id identifier, void (^done)(NSError *)) {
        dispatch_async(dispatch_get_main_queue(), ^{ done(nil); });
    }, "v@:@@?", YES);
}

static void installEventKit(void) {
    const char *names[] = {"requestFullAccessToEventsWithCompletion:", "requestWriteOnlyAccessToEventsWithCompletion:",
                           "requestFullAccessToRemindersWithCompletion:"};
    for (int i = 0; i < 3; i++) {
        NSUInteger type = i == 2 ? 1 : 0;       // EKEntityTypeEvent, EKEntityTypeReminder
        add("EKEventStore", names[i], ^(id store, void (^done)(BOOL, NSError *)) {
            ((void (*)(id, SEL, NSUInteger, id))objc_msgSend)(store, sel_registerName("requestAccessToEntityType:completion:"),
                                                              type, done);
        }, "v@:@?", NO);
    }
}

// duration and bounce, as iOS 17 defines them, in the mass/stiffness/damping iOS 16 takes.
static void spring(double duration, double bounce, double *stiffness, double *damping) {
    double period = duration > 0 ? duration : 0.5, ratio = bounce >= 0 ? 1 - bounce : 1 / (1 + bounce);
    double omega = 2 * M_PI / period;
    *stiffness = omega * omega;
    *damping = 2 * ratio * omega;
}

static void installAnimation(void) {
    add("UISpringTimingParameters", "initWithDuration:bounce:initialVelocity:", ^id(id self, double duration, double bounce, CGVector velocity) {
        double stiffness, damping;
        spring(duration, bounce, &stiffness, &damping);
        return ((id (*)(id, SEL, double, double, double, CGVector))objc_msgSend)(
            self, sel_registerName("initWithMass:stiffness:damping:initialVelocity:"), 1.0, stiffness, damping, velocity);
    }, "@@:dd{CGVector=dd}", NO);
    add("UISpringTimingParameters", "initWithDuration:bounce:", ^id(id self, double duration, double bounce) {
        double stiffness, damping;
        spring(duration, bounce, &stiffness, &damping);
        return ((id (*)(id, SEL, double, double, double, CGVector))objc_msgSend)(
            self, sel_registerName("initWithMass:stiffness:damping:initialVelocity:"), 1.0, stiffness, damping, CGVectorMake(0, 0));
    }, "@@:dd", NO);
    add("CASpringAnimation", "initWithPerceptualDuration:bounce:", ^id(id self, double duration, double bounce) {
        double stiffness, damping;
        spring(duration, bounce, &stiffness, &damping);
        id animation = ((id (*)(id, SEL))objc_msgSend)(self, sel_registerName("init"));
        ((void (*)(id, SEL, double))objc_msgSend)(animation, sel_registerName("setStiffness:"), stiffness);
        ((void (*)(id, SEL, double))objc_msgSend)(animation, sel_registerName("setDamping:"), damping);
        double settle = ((double (*)(id, SEL))objc_msgSend)(animation, sel_registerName("settlingDuration"));
        ((void (*)(id, SEL, double))objc_msgSend)(animation, sel_registerName("setDuration:"), settle);
        return animation;
    }, "@@:dd", NO);
}

// iOS 17 renamed countryCode to regionCode. An unrelated system class also has a regionCode, so selector_risk.py's
// any-class check does not list it.
static void installLocale(void) {
    add("NSLocale", "regionCode", ^id(NSLocale *self) { return self.countryCode; }, "@@:", NO);
    add("NSLocale", "languageIdentifier", ^id(NSLocale *self) {
        NSString *identifier = [self.localeIdentifier componentsSeparatedByString:@"@"].firstObject;
        return [NSLocale canonicalLanguageIdentifierFromString:identifier];
    }, "@@:", NO);
}

static void installMisc(void) {
    add("PKToolPicker", "initWithToolItems:", ^id(id self, NSArray *items) {
        return ((id (*)(id, SEL))objc_msgSend)(self, sel_registerName("init"));
    }, "@@:@", NO);
    add("UIScrollView", "stopScrollingAndZooming", ^(id self) {
        CGPoint offset = ((CGPoint (*)(id, SEL))objc_msgSend)(self, sel_registerName("contentOffset"));
        ((void (*)(id, SEL, CGPoint, BOOL))objc_msgSend)(self, sel_registerName("setContentOffset:animated:"), offset, NO);
    }, "v@:", NO);
    add("UITabBarController", "setTabBarHidden:animated:", ^(id self, BOOL hidden, BOOL animated) {
        id bar = ((id (*)(id, SEL))objc_msgSend)(self, sel_registerName("tabBar"));
        ((void (*)(id, SEL, BOOL))objc_msgSend)(bar, sel_registerName("setHidden:"), hidden);
    }, "v@:BB", NO);
    add("UITabBarController", "setTabBarHidden:", ^(id self, BOOL hidden) {
        id bar = ((id (*)(id, SEL))objc_msgSend)(self, sel_registerName("tabBar"));
        ((void (*)(id, SEL, BOOL))objc_msgSend)(bar, sel_registerName("setHidden:"), hidden);
    }, "v@:B", NO);
    add("UIApplication", "activateSceneSessionForRequest:errorHandler:", ^(id self, id request, void (^failed)(NSError *)) {
        if (failed) dispatch_async(dispatch_get_main_queue(), ^{
            failed([NSError errorWithDomain:NSCocoaErrorDomain code:NSFeatureUnsupportedError userInfo:nil]);
        });
    }, "v@:@@?", NO);
    // Copies made "with a change" keep what they were given: a nil trait collection is not usable.
    add("UITraitCollection", "traitCollectionByModifyingTraits:", ^id(id self, id changes) { return self; }, "@@:@?", NO);
    add("UITraitCollection", "traitCollectionByReplacingObject:forTrait:", ^id(id self, id value, id trait) { return self; }, "@@:@@", NO);
    add("UITraitCollection", "traitCollectionWithImageDynamicRange:", ^id(id self, NSInteger range) {
        return ((id (*)(id, SEL))objc_msgSend)(self, sel_registerName("currentTraitCollection"));
    }, "@@:q", YES);
    add("UITraitCollection", "traitCollectionWithTraits:", ^id(id self, id changes) {
        return ((id (*)(id, SEL))objc_msgSend)(self, sel_registerName("currentTraitCollection"));
    }, "@@:@?", YES);
}

__attribute__((constructor))
static void installAppSelectorGaps(void) {
    Class object = objc_getClass("NSObject");
    Class responder = objc_allocateClassPair(object, "EncoreAppZeroResponder", 0);
    if (!responder) return;
    for (size_t i = 0; i < sizeof kSelectors / sizeof *kSelectors; i++)
        class_addMethod(responder, sel_registerName(kSelectors[i]), (IMP)zeroReply, "v@:");
    objc_registerClassPair(responder);
    gResponder = class_createInstance(responder, 0);
    gResponderClass = responder;
    SEL forwarding = sel_registerName("forwardingTargetForSelector:");
    Method instance = class_getInstanceMethod(object, forwarding);
    if (instance) gOriginal = (id (*)(id, SEL, SEL))method_setImplementation(instance, (IMP)forwardMissing);
    Method classMethod = class_getClassMethod(object, forwarding);
    if (classMethod) gOriginalClass = (id (*)(id, SEL, SEL))method_setImplementation(classMethod, (IMP)forwardMissingClass);
    // The frameworks of the classes below are loaded by the app's own links, after this library.
    dispatch_block_t install = ^{ installWebKit(); installEventKit(); installAnimation(); installLocale(); installMisc(); };
    install();
    dispatch_async(dispatch_get_main_queue(), install);
}
