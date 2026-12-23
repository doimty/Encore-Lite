// `#available` for versions up to the app's own minimum. Code built for that minimum has the check compiled away
// and uses the newer API regardless, while a dependency built for an older target asks at run time and, told the
// truth, takes the old path: the two halves then disagree (swift-perception in Proton VPN force-casts its own
// registrar to Observation's and traps). Versions above the minimum are answered truthfully, so nothing newer is
// switched on. Only apps on the ported SwiftUI and widgets use encore_availability_check: rewrite_app.py renames their import of
// __availability_version_check to the function below.
#include <CoreFoundation/CoreFoundation.h>
#include <dispatch/dispatch.h>
#include <stdbool.h>
#include <stdint.h>

typedef struct { uint32_t platform, version; } encore_build_version;   // version is 0xMMMMmmpp
extern bool _availability_version_check(uint32_t count, encore_build_version versions[]);

enum { PLATFORM_IOS = 2 };
static uint32_t minimum;

static void read_minimum(void *unused) {
    CFTypeRef text = CFBundleGetMainBundle() ? CFBundleGetValueForInfoDictionaryKey(CFBundleGetMainBundle(), CFSTR("MinimumOSVersion")) : NULL;
    if (!text || CFGetTypeID(text) != CFStringGetTypeID()) return;
    CFArrayRef parts = CFStringCreateArrayBySeparatingStrings(NULL, (CFStringRef)text, CFSTR("."));
    if (!parts) return;
    uint32_t major = CFArrayGetCount(parts) > 0 ? (uint32_t)CFStringGetIntValue(CFArrayGetValueAtIndex(parts, 0)) : 0;
    uint32_t minor = CFArrayGetCount(parts) > 1 ? (uint32_t)CFStringGetIntValue(CFArrayGetValueAtIndex(parts, 1)) : 0;
    minimum = major << 16 | (minor & 0xff) << 8;
    CFRelease(parts);
}

// The same for iOS 17 only, for swift-perception's own framework in apps on iOS 16's SwiftUI. What it does for iOS 17 is use
// Observation, which the compat library provides; for later versions it would call Swift runtime functions iOS 16 lacks.
__attribute__((visibility("default"), used))
bool encore_observation_check(uint32_t count, encore_build_version versions[]) {
    static dispatch_once_t once;
    dispatch_once_f(&once, NULL, read_minimum);
    for (uint32_t i = 0; i < count; i++)
        if (versions[i].platform == PLATFORM_IOS && versions[i].version >> 16 == 17 && versions[i].version <= minimum) return true;
    return _availability_version_check(count, versions);
}

__attribute__((visibility("default"), used))
bool encore_availability_check(uint32_t count, encore_build_version versions[]) {
    static dispatch_once_t once;
    dispatch_once_f(&once, NULL, read_minimum);
    for (uint32_t i = 0; i < count; i++)
        if (versions[i].platform == PLATFORM_IOS && versions[i].version <= minimum) return true;
    return _availability_version_check(count, versions);
}
