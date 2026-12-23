// iOS 16 copies conditional witness arguments verbatim. A Swift 5.9 caller
// may supply an untagged pack on its stack, which expires after this lookup.
#include <dlfcn.h>
#include <stdint.h>
#include <stddef.h>
#include <pthread.h>

typedef const void *(*Lookup)(const uint32_t *, const uintptr_t *, const void *const *);
static Lookup nativeLookup;
static pthread_once_t lookupOnce = PTHREAD_ONCE_INIT;
static void resolveLookup(void) {
    void *core = dlopen("/usr/lib/swift/libswiftCore.dylib", RTLD_NOLOAD | RTLD_LAZY);
    if (core) nativeLookup = (Lookup)dlsym(core, "swift_getWitnessTable");
}

extern const void *swift_allocateWitnessTablePack(const void *const *, size_t) __attribute__((swiftcall));

__attribute__((visibility("default")))
const void *swift_getWitnessTable(const uint32_t *descriptor, const uintptr_t *metadata,
                                 const void *const *arguments) {
    pthread_once(&lookupOnce, resolveLookup);
    if (!nativeLookup) __builtin_trap();
    // Single conditional protocol requirement on the sole pack of a struct.
    // Shape zero is its first generic argument, after kind and descriptor.
    if (descriptor && descriptor[3] == 0x20108 && descriptor[4] == 0xa0 &&
        metadata && metadata[0] == 0x200 && arguments && arguments[0] &&
        !((uintptr_t)arguments[0] & 1)) {
        const void *stable = swift_allocateWitnessTablePack(arguments[0], metadata[2]);
        return nativeLookup(descriptor, metadata, &stable);
    }
    return nativeLookup(descriptor, metadata, arguments);
}
