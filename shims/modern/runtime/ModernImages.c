// Load-time support for EncoreModern images (iOS 27 cache images relinked by
// scripts/modern/relink27 and loaded from /usr/lib/encore27).
//
//  * Selector slots. The iOS 27 cache let code take the address of a selector string directly
//    (and moved objc_msgSend$sel stubs into shared islands). The relinker turns both into loads
//    from slots listed in (__DATA_DIRTY, __encore_selfix); each slot holds a C string and must hold
//    the registered selector before the image's code runs. dyld calls add-image callbacks before
//    the image's initializers.
//  * Renderer configuration. RenderBox 27's GPU path needs iOS 27 Metal shaders, which iOS 16
//    cannot compile, so it runs its CPU path; Liquid Glass needs render-server filters iOS 16's
//    backboardd does not have, so SwiftUI is told the hardware check fails.
#include <CoreFoundation/CoreFoundation.h>
#include <mach-o/dyld.h>
#include <mach-o/getsect.h>
#include <objc/runtime.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

// Idempotent (a registered selector re-registers to itself); also called by the other add-image callbacks of
// this library before they touch an image's classes (see shims/mobile/CompatLibrary.h).
__attribute__((visibility("hidden"))) void encoreRegisterSelectorSlots(const struct mach_header *mh, intptr_t slide) {
    (void)slide;
    unsigned long size = 0;
    uintptr_t *list = (uintptr_t *)getsectiondata((const struct mach_header_64 *)mh, "__DATA_DIRTY", "__encore_selfix", &size);
    if (!list || !size) return;
    for (unsigned long i = 0; i < size / sizeof(uintptr_t); i++) {
        const char **slot = (const char **)list[i];
        if (slot && *slot) *slot = (const char *)sel_registerName(*slot);
    }
}

static void setDefault(CFStringRef key, CFTypeRef value) {
    CFPreferencesSetAppValue(key, value, kCFPreferencesCurrentApplication);
}

__attribute__((constructor))
static void installModernImages(void) {
    setenv("RB_DISABLE_GPU", "1", 0);
    // Volatile for this process: SwiftUI reads these through user defaults.
    setDefault(CFSTR("com.apple.SwiftUI.FailSolariumHardwareCheck"), kCFBooleanTrue);
    setDefault(CFSTR("UIDesignRequiresCompatibility"), kCFBooleanTrue);
    _dyld_register_func_for_add_image(encoreRegisterSelectorSlots);
}
