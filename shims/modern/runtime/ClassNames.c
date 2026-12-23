// Ported SwiftUI classes share their Objective-C names with the iOS 16 SwiftUI that system frameworks load
// (SafariServices, overlays), and name lookups return the system class first. UIKit instantiates a SwiftUI
// App's delegate and scene delegate by name, so such an app got iOS 16's AppSceneDelegate and no window.
// Names defined by both now resolve to the ported class.
//
// The hook runs inside every class lookup of the process, so this file is plain C (no ARC): an automatic retain
// of a class object sends a message, which runs +initialize, which looks classes up again and deadlocks.
#include <objc/runtime.h>
#include <dlfcn.h>
#include <mach-o/dyld.h>
#include <mach-o/getsect.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

// The same holds for CoreData 27 (loaded only for SwiftData apps) next to iOS 16's CoreData: entity descriptions name
// their classes ("NSManagedObject"), and a lookup must return the class of the copy the ported SwiftData uses.
struct ported { const char *name; const void *cls; int coreData; };
static struct ported *table;   // sorted by name; written once before the hook is installed
static size_t count;
static int hasCoreData;

static Class (*originalLookUp)(const char *);
static SEL gSelf;   // registered before the hook: registering takes runtime locks

static int compare(const void *a, const void *b) {
    return strcmp(((const struct ported *)a)->name, ((const struct ported *)b)->name);
}

static Class lookUp(const char *name) {
    int swiftName = name && (!strncmp(name, "SwiftUI.", 8) || !strncmp(name, "_Tt", 3));
    if (name && (swiftName || hasCoreData)) {          // CoreData's classes are NS*, _CD*, _PF*, ...
        struct ported key = {name, NULL, 0};
        const struct ported *found = bsearch(&key, table, count, sizeof *table, compare);
        if (found && (swiftName || found->coreData)) {
            Class cls = (Class)found->cls;
            // Realize it, as a lookup would, without running +initialize (which can itself look classes up and
            // deadlock): class_getInstanceMethod realizes but does not initialize.
            class_getInstanceMethod(cls, gSelf);
            return cls;
        }
    }
    return originalLookUp(name);
}

// objc_getClass and objc_lookUpClass are each `cbz x0, ...; b <shared lookup>`: too short to patch (ellekit would
// plant a breakpoint, which an app process cannot service). Hook the shared function they branch to.
static void *branchTarget(const char *symbol) {
    const uint32_t *code = dlsym(RTLD_DEFAULT, symbol);
    for (int i = 0; code && i < 4; i++) {
        if ((code[i] & 0xfc000000) != 0x14000000) continue;
        int64_t imm = code[i] & 0x03ffffff;
        if (imm & 0x02000000) imm -= 0x04000000;
        return (void *)(code + i + imm);
    }
    return NULL;
}

__attribute__((constructor))
static void installPortedClassNames(void) {
    size_t capacity = 0;
    for (uint32_t i = 0; i < _dyld_image_count(); i++) {
        const char *path = _dyld_get_image_name(i);
        if (!path || !strstr(path, "/usr/lib/encore27/")) continue;
        const struct mach_header_64 *header = (const void *)_dyld_get_image_header(i);
        const char *segments[] = {"__DATA_CONST", "__DATA", "__DATA_DIRTY"};
        for (int s = 0; s < 3; s++) {
            unsigned long size = 0;
            const void **classes = (const void **)(void *)getsectiondata(header, segments[s], "__objc_classlist", &size);
            for (unsigned long c = 0; classes && c < size / sizeof *classes; c++) {
                Class cls = (Class)classes[c];
                // class_getName reads the name without realizing the class. Looking names up here would realize
                // ported Swift classes before this library's runtime fixes are installed.
                const char *name = class_getName(cls);
                if (!name) continue;
                if (count == capacity) {
                    capacity = capacity ? 2 * capacity : 64;
                    table = realloc(table, capacity * sizeof *table);
                    if (!table) return;
                }
                table[count].name = strdup(name);
                table[count].cls = classes[c];
                table[count].coreData = strstr(path, "/CoreData.framework/") != NULL;
                hasCoreData |= table[count].coreData;
                count++;
            }
        }
    }
    if (!count) return;
    gSelf = sel_registerName("self");
    qsort(table, count, sizeof *table, compare);
    void *ellekit = dlopen("/usr/lib/libellekit.dylib", RTLD_LAZY);
    void (*hook)(void *, void *, void **) = ellekit ? (void (*)(void *, void *, void **))dlsym(ellekit, "MSHookFunction") : NULL;
    void *target = branchTarget("objc_lookUpClass");
    if (hook && target && target == branchTarget("objc_getClass")) hook(target, (void *)lookUp, (void **)&originalLookUp);
}
