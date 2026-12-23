// A normal two-level client. All pointers must resolve before main.
#include <stdio.h>
#include <dlfcn.h>

extern const void *const imports[];
int main(void) {
    unsigned count = 0;
    for (unsigned i = 0; i < IMPORT_COUNT; ++i) count += imports[i] != NULL;
    printf("%u/%u startup imports bound\n", count, IMPORT_COUNT);
    if (count != IMPORT_COUNT) return 1;

    // Check the named providers separately. A global name lookup alone can
    // succeed even when a client's original two-level import would fail.
    const char *paths[] = {
        "/usr/lib/swift/libswiftCore.dylib",
        "/System/Library/Frameworks/AppIntents.framework/AppIntents"
    };
    const char *names[] = {"$ss20__StaticArrayStorageCN", "$s10AppIntents18LiveActivityIntentMp"};
    void *compat = dlopen("/usr/lib/EncoreApps16.dylib", RTLD_NOLOAD | RTLD_FIRST | RTLD_LAZY);
    if (!compat) return 2;
    for (unsigned i = 0; i < 2; ++i) {
        void *provider = dlopen(paths[i], RTLD_NOLOAD | RTLD_FIRST | RTLD_LAZY);
        if (!provider) return 3;
        void *impl = dlsym(compat, names[i]);
        printf("%s  system=%s  backport=%s\n", names[i], dlsym(provider, names[i]) ? "yes" : "no",
               impl ? "yes" : "no");
        if (!impl) return 4;
        dlclose(provider);
    }
    dlclose(compat);
    return 0;
}
