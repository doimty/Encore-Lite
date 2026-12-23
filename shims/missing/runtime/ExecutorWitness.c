// Calls an Executor witness that the iOS 16 runtime left out of the witness table.
//
// A client conformance to a resilient protocol carries {requirement, witness} pairs. enqueue(Job) and
// enqueue(ExecutorJob) have NULL requirements here (Descriptors.s), so the runtime skips them; they are the
// only NULL entries of an Executor conformance and are emitted in requirement order (Job, ExecutorJob).
// Word 0 of a Swift witness table points to its conformance descriptor. Stable ABI, no pointer
// authentication on arm64 (A11).
#include <stdbool.h>
#include <stdint.h>
#include <stddef.h>

// Executor is class-bound, so a witness takes the object itself in the context register.
typedef __attribute__((swiftcall)) void (*EnqueueWitness)(void *job, const void *selfType, const void *witnessTable,
                                                          __attribute__((swift_context)) void *self);

extern const void *swift_getObjectType(void *object);

static const void *relativeDirect(const int32_t *field) {
    return *field ? (const char *)field + *field : NULL;
}

// Relative pointer whose low bit selects a pointer-sized indirection (the GOT slot of an imported descriptor).
static const void *relativeIndirectable(const int32_t *field) {
    int32_t offset = *field;
    if (!offset) return NULL;
    const char *target = (const char *)field + (offset & ~1);
    return (offset & 1) ? *(const void *const *)target : (const void *)target;
}

enum {
    kIsRetroactive = 1u << 6,
    kNumConditionalRequirementsShift = 8,
    kHasResilientWitnesses = 1u << 16,
    kNumPackShapesShift = 24,
};

static const void *droppedWitness(const void *witnessTable, bool executorJob) {
    const char *descriptor = *(const char *const *)witnessTable;
    uint32_t flags = *(const uint32_t *)(descriptor + 12);
    if (!(flags & kHasResilientWitnesses)) return NULL;
    const char *p = descriptor + 16;
    if (flags & kIsRetroactive) p += 4;
    p += 12 * ((flags >> kNumConditionalRequirementsShift) & 0xff);
    uint32_t packShapes = flags >> kNumPackShapesShift;
    if (packShapes) p += 4 + 8 * packShapes;
    uint32_t count = *(const uint32_t *)p;
    p += 4;
    const void *found = NULL;
    for (uint32_t i = 0; i < count; i++, p += 8) {
        if (relativeIndirectable((const int32_t *)p)) continue;
        found = relativeDirect((const int32_t *)(p + 4));
        if (!executorJob) break;      // first dropped entry: Job. Last dropped entry: ExecutorJob.
    }
    return found;
}

__attribute__((swiftcall, visibility("hidden")))
bool encore_enqueue_dropped_witness(void *job, void *executor, const void *witnessTable, bool executorJob) {
    EnqueueWitness witness = (EnqueueWitness)droppedWitness(witnessTable, executorJob);
    if (!witness) return false;
    witness(job, swift_getObjectType(executor), witnessTable, executor);
    return true;
}
