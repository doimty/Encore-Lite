// C ABI entry points of the Swift 6.x runtime that iOS 16 lacks, written on top of what iOS 16 exports.
//
//  * swift_getFixedArrayTypeMetadata: a faithful port of swift-6.4.2 stdlib/public/runtime/Metadata.cpp
//    (FixedArrayCacheEntry) -- the metadata of Builtin.FixedArray<count, Element> that InlineArray stores.
//  * swift_task_isCancelledWithFlags / swift_task_isCurrentExecutorWithFlags / swift_job_run_on_task_executor:
//    thin forwards to the iOS 16 entry points. Cancellation shields, executor-check flags and task-executor
//    preferences do not exist on iOS 16 and are dropped (see docs/modern/swift-runtime.md, "degraded").
//  * (swift_task_deinitOnExecutor moved to shims/missing/runtime/DeinitOnExecutor.c)
//    (Actor.cpp, swift-6.4.2) minus the default-actor tryLock fast path, which needs libswift_Concurrency
//    internals; see the comment at the function.
#include <pthread.h>
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

// ---- layouts shared with the iOS 16 runtime (stable ABI) -------------------------------------------------
typedef struct Metadata Metadata;
typedef struct OpaqueValue OpaqueValue;
typedef struct { void *buf[3]; } ValueBuffer;

typedef struct ValueWitnessTable {
    OpaqueValue *(*initializeBufferWithCopyOfBuffer)(ValueBuffer *, ValueBuffer *, const Metadata *);
    void (*destroy)(OpaqueValue *, const Metadata *);
    OpaqueValue *(*initializeWithCopy)(OpaqueValue *, OpaqueValue *, const Metadata *);
    OpaqueValue *(*assignWithCopy)(OpaqueValue *, OpaqueValue *, const Metadata *);
    OpaqueValue *(*initializeWithTake)(OpaqueValue *, OpaqueValue *, const Metadata *);
    OpaqueValue *(*assignWithTake)(OpaqueValue *, OpaqueValue *, const Metadata *);
    unsigned (*getEnumTagSinglePayload)(const OpaqueValue *, unsigned, const Metadata *);
    void (*storeEnumTagSinglePayload)(OpaqueValue *, unsigned, unsigned, const Metadata *);
    size_t size;
    size_t stride;
    uint32_t flags;
    uint32_t extraInhabitantCount;
} ValueWitnessTable;

enum {
    kAlignmentMask = 0x000000FF, kIsNonPOD = 0x00010000, kIsNonInline = 0x00020000,
    kIsNonBitwiseTakable = 0x00100000, kIsNonCopyable = 0x00800000,
    kIsAddressableForDependencies = 0x02000000,  // new in 6.2, ignored by the iOS 16 runtime
    kMetadataKindFixedArray = 8 | 0x100 /*runtime private*/ | 0x200 /*non-heap*/,
};

struct Metadata { uintptr_t kind; };
// Memory image of FullMetadata<FixedArrayTypeMetadata>: the value witness table pointer sits just before kind.
typedef struct FixedArrayEntry {
    struct FixedArrayEntry *next;
    ValueWitnessTable witnesses;
    const ValueWitnessTable *vwtPointer;  // metadata[-1]
    Metadata header;                      // <- the metadata pointer
    intptr_t count;
    const Metadata *element;
} FixedArrayEntry;

typedef struct { const Metadata *value; size_t state; } MetadataResponse;

extern __attribute__((swiftcall)) MetadataResponse swift_checkMetadataState(size_t request, const Metadata *type);
extern const char swiftEmptyTupleMetadata[] __asm__("_$sytN");

static inline const ValueWitnessTable *vwt(const Metadata *m) { return ((const ValueWitnessTable *const *)m)[-1]; }
static inline const FixedArrayEntry *entryOf(const Metadata *m) {
    return (const FixedArrayEntry *)((const char *)m - offsetof(FixedArrayEntry, header));
}
static inline intptr_t realizedCount(const FixedArrayEntry *e) { return e->count < 0 ? 0 : e->count; }

// ---- vector value witnesses (Metadata.cpp vector_*) ------------------------------------------------------
static void vector_destroy(OpaqueValue *dest, const Metadata *m) {
    if (!(vwt(m)->flags & kIsNonPOD)) return;
    const FixedArrayEntry *e = entryOf(m);
    size_t stride = vwt(e->element)->stride;
    char *p = (char *)dest;
    for (intptr_t i = 0; i < realizedCount(e); ++i, p += stride) vwt(e->element)->destroy((OpaqueValue *)p, e->element);
}

#define ELEMENTWISE(NAME, FIELD)                                                                          \
    static OpaqueValue *vector_##NAME(OpaqueValue *dest, OpaqueValue *src, const Metadata *m) {           \
        if (!(vwt(m)->flags & kIsNonPOD)) { memcpy(dest, src, vwt(m)->size); return dest; }               \
        const FixedArrayEntry *e = entryOf(m);                                                            \
        size_t stride = vwt(e->element)->stride;                                                          \
        char *d = (char *)dest, *s = (char *)src;                                                         \
        for (intptr_t i = 0; i < realizedCount(e); ++i, d += stride, s += stride)                         \
            vwt(e->element)->FIELD((OpaqueValue *)d, (OpaqueValue *)s, e->element);                      \
        return dest;                                                                                      \
    }
ELEMENTWISE(initializeWithCopy, initializeWithCopy)
ELEMENTWISE(assignWithCopy, assignWithCopy)
ELEMENTWISE(initializeWithTake, initializeWithTake)
ELEMENTWISE(assignWithTake, assignWithTake)

extern __attribute__((swiftcall)) void *swift_retain(void *);

static OpaqueValue *projectBuffer(ValueBuffer *buffer, const Metadata *m) {
    const ValueWitnessTable *w = vwt(m);
    if (!(w->flags & kIsNonInline)) return (OpaqueValue *)buffer;
    size_t alignMask = w->flags & kAlignmentMask;
    size_t offset = (16 /*sizeof(HeapObject)*/ + alignMask) & ~alignMask;
    return (OpaqueValue *)(*(char **)buffer + offset);
}
static OpaqueValue *vector_initializeBufferWithCopyOfBuffer(ValueBuffer *dest, ValueBuffer *src, const Metadata *m) {
    if (!(vwt(m)->flags & kIsNonInline))
        return vector_initializeWithCopy(projectBuffer(dest, m), projectBuffer(src, m), m);
    void *ref = *(void **)src;
    *(void **)dest = ref;
    swift_retain(ref);
    return projectBuffer(dest, m);
}
static unsigned vector_getEnumTagSinglePayload(const OpaqueValue *v, unsigned numEmpty, const Metadata *m) {
    const FixedArrayEntry *e = entryOf(m);
    return vwt(e->element)->getEnumTagSinglePayload(v, numEmpty, e->element);
}
static void vector_storeEnumTagSinglePayload(OpaqueValue *v, unsigned which, unsigned numEmpty, const Metadata *m) {
    const FixedArrayEntry *e = entryOf(m);
    vwt(e->element)->storeEnumTagSinglePayload(v, which, numEmpty, e->element);
}

// ---- cache -----------------------------------------------------------------------------------------------
static pthread_mutex_t gLock = PTHREAD_MUTEX_INITIALIZER;
static FixedArrayEntry *gEntries;

__attribute__((visibility("default"), swiftcall))
MetadataResponse swift_getFixedArrayTypeMetadata(size_t request, intptr_t count, const Metadata *element) {
    (void)request;
    // An empty array is laid out like an empty tuple (and, like Apple's runtime, has no unique identity).
    if (count <= 0) return (MetadataResponse){(const Metadata *)swiftEmptyTupleMetadata, 0};

    pthread_mutex_lock(&gLock);
    for (FixedArrayEntry *e = gEntries; e; e = e->next) {
        if (e->count == count && e->element == element) {
            pthread_mutex_unlock(&gLock);
            return (MetadataResponse){&e->header, 0};
        }
    }
    pthread_mutex_unlock(&gLock);

    // The element must be fully laid out before we can derive the array's layout from it.
    MetadataResponse r = swift_checkMetadataState(0 /* Complete, blocking */, element);
    if (r.state != 0) r = swift_checkMetadataState(0, element);
    const ValueWitnessTable *ew = vwt(element);

    FixedArrayEntry *n = calloc(1, sizeof(*n));
    n->header.kind = kMetadataKindFixedArray;
    n->count = count;
    n->element = element;
    n->vwtPointer = &n->witnesses;
    size_t arraySize = ew->stride * (size_t)count;
    ValueWitnessTable *w = &n->witnesses;
    w->size = w->stride = arraySize;
    size_t alignment = (ew->flags & kAlignmentMask) + 1;
    bool inlineOK = !(ew->flags & kIsNonBitwiseTakable) && arraySize <= sizeof(ValueBuffer) && alignment <= sizeof(void *);
    w->flags = (ew->flags & ~kIsNonInline) | (inlineOK ? 0 : kIsNonInline) | kIsAddressableForDependencies;
    w->extraInhabitantCount = ew->extraInhabitantCount;
    w->initializeBufferWithCopyOfBuffer = vector_initializeBufferWithCopyOfBuffer;
    w->destroy = vector_destroy;
    w->initializeWithCopy = vector_initializeWithCopy;
    w->assignWithCopy = vector_assignWithCopy;
    w->initializeWithTake = vector_initializeWithTake;
    w->assignWithTake = vector_assignWithTake;
    w->getEnumTagSinglePayload = vector_getEnumTagSinglePayload;
    w->storeEnumTagSinglePayload = vector_storeEnumTagSinglePayload;

    pthread_mutex_lock(&gLock);
    for (FixedArrayEntry *e = gEntries; e; e = e->next) {          // lost a race: reuse the winner
        if (e->count == count && e->element == element) {
            pthread_mutex_unlock(&gLock);
            free(n);
            return (MetadataResponse){&e->header, 0};
        }
    }
    n->next = gEntries;
    gEntries = n;
    pthread_mutex_unlock(&gLock);
    return (MetadataResponse){&n->header, 0};
}

// ---- Concurrency entry points ---------------------------------------------------------------------------
typedef struct { void *identity; uintptr_t implementation; } ExecutorRef;   // SerialExecutorRef / TaskExecutorRef
extern __attribute__((swiftcall)) bool swift_task_isCancelled(void *task);
extern __attribute__((swiftcall)) bool swift_task_isCurrentExecutor(ExecutorRef executor);
extern __attribute__((swiftcall)) void swift_job_run(void *job, ExecutorRef executor);

// Cancellation shields (6.3) do not exist on iOS 16: the flag is ignored and the real state is returned.
__attribute__((visibility("default"), swiftcall))
bool swift_task_isCancelledWithFlags(void *task, uint64_t flags) {
    (void)flags;
    return swift_task_isCancelled(task);
}

// flags: Assert (0x8) / MustNotAssert (0x10) only change what happens on failure. iOS 16 never asserts here;
// bit 1 of the implementation word marks a "complex equality" executor in 6.x and is unknown to iOS 16.
__attribute__((visibility("default"), swiftcall))
bool swift_task_isCurrentExecutorWithFlags(ExecutorRef executor, uint64_t flags) {
    (void)flags;
    executor.implementation &= ~(uintptr_t)2;
    return swift_task_isCurrentExecutor(executor);
}

// Task executor preference does not exist on iOS 16: run the job on the generic serial executor.
__attribute__((visibility("default"), swiftcall))
void swift_job_run_on_task_executor(void *job, ExecutorRef taskExecutor) {
    (void)taskExecutor;
    swift_job_run(job, (ExecutorRef){0, 0});
}

// swift_task_deinitOnExecutor (isolated deinit): shims/missing/runtime/DeinitOnExecutor.c.
