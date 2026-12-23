// SwiftUICore asks dyld which SDK the app was linked with, naming releases by "version set" (0x07e80000 is the
// autumn 2024 systems). iOS 16's dyld knows none after its own and answers no, so SwiftUI 27 gave every app its
// iOS 16-era behavior: a LazyHGrid of flexible rows took the height of one row, for example. These answer the later
// sets from the app's own versions. build_modern.py binds the ported libraries' imports here ("modern-forced").
//
// Off unless the app is listed in shims/modern/linked-on.txt (a file of its name in /usr/lib/encore27/linked-on): with
// it on, a Menu that has a button style of the app's own takes its space but is not drawn (`encore-swiftui-harness
// menu`), which hid Lumo's "+". `.plain` menus are missing either way.
//
// iOS 26 and later still get no: they switch on the new design, whose UIKit and GPU support is not here.
#include <CoreFoundation/CoreFoundation.h>
#include <dispatch/dispatch.h>
#include <dlfcn.h>
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>

typedef struct { uint32_t platform, version; } build_version;
extern uint32_t dyld_get_program_sdk_version(void);
extern uint32_t dyld_get_program_min_os_version(void);

enum { ANY_PLATFORM = 0xffffffff, FIRST_UNKNOWN = 0x07e70901, NEW_DESIGN = 0x07e90000 };
// From iOS 27's dyld: version set, iOS version.
static const uint32_t kSets[][2] = {
    {0x07e70901, 0x110000}, {0x07e70c01, 0x110100}, {0x07e70d01, 0x110200}, {0x07e70e01, 0x110300},
    {0x07e70f01, 0x110400}, {0x07e71001, 0x110500}, {0x07e71101, 0x110700}, {0x07e80000, 0x120000},
    {0x07e80100, 0x120100}, {0x07e80200, 0x120200}, {0x07e80300, 0x120300}, {0x07e80400, 0x120400},
    {0x07e80500, 0x120500}, {0x07e80600, 0x120600},
};

// The first set answered no. Diagnostic override: `launchctl setenv ENCORE_LINKED_ON 0x07e90000`.
static uint32_t limit = FIRST_UNKNOWN;
static void read_limit(void *unused) {
    const char *override = getenv("ENCORE_LINKED_ON");
    if (override) { limit = (uint32_t)strtoul(override, NULL, 0); return; }
    CFStringRef name = CFBundleGetMainBundle() ? CFBundleGetIdentifier(CFBundleGetMainBundle()) : NULL;
    char identifier[256], path[320];
    if (!name || !CFStringGetCString(name, identifier, sizeof identifier, kCFStringEncodingUTF8)) return;
    snprintf(path, sizeof path, "/usr/lib/encore27/linked-on/%s", identifier);
    if (access(path, F_OK) == 0) limit = NEW_DESIGN;
}

static bool at_least(build_version wanted, uint32_t program, const char *original) {
    if (wanted.platform != ANY_PLATFORM || wanted.version < FIRST_UNKNOWN) {
        bool (*next)(build_version) = (bool (*)(build_version))dlsym(RTLD_NEXT, original);
        return next && next(wanted);
    }
    static dispatch_once_t once;
    dispatch_once_f(&once, NULL, read_limit);
    if (wanted.version >= NEW_DESIGN || wanted.version >= limit) return false;
    for (size_t i = 0; i < sizeof kSets / sizeof *kSets; i++)
        if (kSets[i][0] >= wanted.version) return program >= kSets[i][1];
    return false;
}

__attribute__((visibility("default"), used))
bool dyld_program_sdk_at_least(build_version wanted) {
    return at_least(wanted, dyld_get_program_sdk_version(), "dyld_program_sdk_at_least");
}

__attribute__((visibility("default"), used))
bool dyld_program_minos_at_least(build_version wanted) {
    return at_least(wanted, dyld_get_program_min_os_version(), "dyld_program_minos_at_least");
}
