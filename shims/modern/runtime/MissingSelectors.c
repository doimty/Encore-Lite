// The ported iOS 27 SwiftUI sends some private messages iOS 16's UIKit lacks (-[UIImage _hasImageAsset] threw
// and killed the app). When one of the listed selectors reaches an object that does not implement it, it is
// forwarded to a responder that returns zero, instead of raising. respondsToSelector: stays NO, so callers that
// check first behave as before; the list is only the selectors no iOS 16 class implements.
#include <objc/runtime.h>
#include <os/log.h>
#include <stddef.h>

static const char *const kSelectors[] = {
#include "SelectorGaps.inc"
};

// Returns 0 / nil / 0.0, including pairs and up to four-double (CGRect) results.
__attribute__((naked)) static void zeroReply(void) {
    __asm__ volatile("mov x0, #0\n" "mov x1, #0\n" "movi d0, #0\n" "movi d1, #0\n" "movi d2, #0\n" "movi d3, #0\n"
                     "ret\n");
}

static Class gResponderClass;
static id gResponder;
static id (*gOriginal)(id, SEL, SEL);
static id (*gOriginalClass)(id, SEL, SEL);

static int handled(SEL selector) {
    return gResponderClass && class_getInstanceMethod(gResponderClass, selector) != NULL;
}

static id forwardMissing(id self, SEL _cmd, SEL selector) {
    if (handled(selector)) {
        os_log_error(OS_LOG_DEFAULT, "encore: missing selector %{public}s on %{public}s", sel_getName(selector),
                     object_getClassName(self));
        return gResponder;
    }
    return gOriginal ? gOriginal(self, _cmd, selector) : NULL;
}

static id forwardMissingClass(id self, SEL _cmd, SEL selector) {
    if (handled(selector)) return gResponder;
    return gOriginalClass ? gOriginalClass(self, _cmd, selector) : NULL;
}

__attribute__((constructor))
static void installMissingSelectors(void) {
    Class object = objc_getClass("NSObject");
    if (!object) return;
    Class responder = objc_allocateClassPair(object, "EncoreZeroResponder", 0);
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
    if (classMethod)
        gOriginalClass = (id (*)(id, SEL, SEL))method_setImplementation(classMethod, (IMP)forwardMissingClass);
}
