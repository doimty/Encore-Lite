// Swift 6 added the `Failure` associated type (and `Failure: Error`) to
// AsyncSequence and AsyncIteratorProtocol. iOS 16's libswift_Concurrency
// predates both requirements, so a rewritten client weak-links their
// requirement descriptors to NULL. The runtime already skips NULL
// descriptors when it instantiates resilient witness tables, but a client
// that asks for `Iterator.Failure` passes the NULL descriptor straight to
// swift_getAssociatedTypeWitness, which indexes the witness table with
// (0 - requirement base) and faults.
//
// The rewriter routes clients' runtime imports through these wrappers
// (shims/mobile/forced.txt). Every call passes through unchanged except a
// NULL associated-type/conformance requirement on those two protocols,
// which resolves to `any Error` and its self-conformance. That is the
// widest correct answer: iOS 16 iterators throw untyped `any Error`.
#include <dlfcn.h>
#include <stddef.h>
#include <stdint.h>

typedef struct {
    const void *value;
    size_t state;
} MetadataResponse;

typedef MetadataResponse (*TypeWitnessFn)(size_t, void *, const void *,
                                          const void *, const void *);
typedef const void *(*ConformanceWitnessFn)(void *, const void *, const void *,
                                            const void *, const void *);
typedef const void *(*MangledNameFn)(const char *, size_t, const void *,
                                     const void *const *);

extern const char sequenceBase __asm__("_$sSciTL");
extern const char iteratorBase __asm__("_$sScITL");
extern const char errorSelfConformance __asm__("_$ss5ErrorWS");

static void *swiftCore(void) {
    static void *handle;
    if (!handle)
        handle = dlopen("/usr/lib/swift/libswiftCore.dylib", RTLD_LAZY | RTLD_NOLOAD);
    return handle;
}

static int failureRequirement(const void *base) {
    return base == &sequenceBase || base == &iteratorBase;
}

static const void *anyError(void) {
    static const void *metadata;
    if (!metadata) {
        MangledNameFn demangle = (MangledNameFn)dlsym(swiftCore(), "swift_getTypeByMangledNameInContext");
        if (demangle)
            metadata = demangle("s5Error_p", 9, NULL, NULL);
    }
    return metadata;
}

__attribute__((visibility("default")))
MetadataResponse swift_getAssociatedTypeWitness(size_t request, void *table,
                                                const void *type, const void *base,
                                                const void *requirement) {
    if (!requirement && failureRequirement(base)) {
        const void *error = anyError();
        if (error)
            return (MetadataResponse){error, 0};
    }
    static TypeWitnessFn original;
    if (!original)
        original = (TypeWitnessFn)dlsym(swiftCore(), "swift_getAssociatedTypeWitness");
    return original(request, table, type, base, requirement);
}

__attribute__((visibility("default")))
const void *swift_getAssociatedConformanceWitness(void *table, const void *type,
                                                  const void *associated, const void *base,
                                                  const void *requirement) {
    if (!requirement && failureRequirement(base))
        return &errorSelfConformance;
    static ConformanceWitnessFn original;
    if (!original)
        original = (ConformanceWitnessFn)dlsym(swiftCore(), "swift_getAssociatedConformanceWitness");
    return original(table, type, associated, base, requirement);
}
