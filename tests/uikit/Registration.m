#include <assert.h>
#include <stdio.h>
#include "../../shims/uikit/Traits.h"

// The registration tests use isolated Objective-C classes on the build host.
// Scrolling implementations belong to the device tests.
_Bool encore_scroll_animating(id object, SEL selector) { return 0; }
_Bool encore_zoom_animating(id object, SEL selector) { return 0; }
void encore_stop_scrolling(id object, SEL selector) {}

static int original(id object, SEL selector) { return 10; }
static int fallback(id object, SEL selector) { return 20; }

static void check(Class base, Class child) {
    SEL existing = sel_registerName("existing");
    SEL absent = sel_registerName("absent");
    assert(class_addMethod(base, existing, (IMP)original, "i@:"));
    add_missing(base, "existing", (IMP)fallback, "i@:");
    add_missing(child, "existing", (IMP)fallback, "i@:");
    assert(class_getMethodImplementation(base, existing) == (IMP)original);
    assert(class_getMethodImplementation(child, existing) == (IMP)original);
    add_missing(child, "absent", (IMP)fallback, "i@:");
    add_missing(child, "absent", (IMP)original, "i@:");
    assert(!class_getInstanceMethod(base, absent));
    assert(class_getMethodImplementation(child, absent) == (IMP)fallback);
}

int main(void) {
    Class base = objc_allocateClassPair(objc_getClass("NSObject"), "EncoreRegistrationBase", 0);
    assert(base);
    objc_registerClassPair(base);
    Class child = objc_allocateClassPair(base, "EncoreRegistrationChild", 0);
    assert(child);
    objc_registerClassPair(child);
    check(base, child);
    check(object_getClass(base), object_getClass(child));
    add_missing(Nil, "skipped", (IMP)fallback, "i@:");
    // Reference the shared entry point without registering real framework methods.
    (void)install_ui_traits;
    puts("Registration tests passed");
}
