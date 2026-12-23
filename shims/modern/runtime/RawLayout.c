// Swift runtime entry points for @_rawLayout structs (Synchronization.Mutex, Atomic, InlineArray storage),
// absent from the iOS 16 runtime: swift_initRawStructMetadata (Swift 5.9) and swift_initRawStructMetadata2
// (Swift 6). Ported from swift-6.4.2 stdlib/public/runtime/Metadata.cpp.
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

typedef struct {
    void *witnesses[8];   // initializeBufferWithCopyOfBuffer ... storeEnumTagSinglePayload
    size_t size;
    size_t stride;
    uint32_t flags;
    uint32_t extraInhabitantCount;
} ValueWitnessTable;

typedef struct {
    size_t size;
    size_t stride;
    uint32_t flags;
    uint32_t extraInhabitantCount;
} TypeLayout;

enum {
    AlignmentMask = 0x000000FF,
    IsNonPOD = 0x00010000,
    IsNonInline = 0x00020000,
    IsNonBitwiseTakable = 0x00100000,
    IsNonCopyable = 0x00800000,
    IsNonBitwiseBorrowable = 0x01000000,
};

enum { IsVWTMutable = 0x100 };   // StructLayoutFlags
enum { RawIsArray = 0x1, RawMovesAsLike = 0x2, RawBitwiseBorrowable = 0x4, RawIsNonPOD = 0x8 };
enum { NumWords_ValueBuffer = 3 };

// The value witness table pointer sits one word before the metadata address point.
static ValueWitnessTable *mutableTable(void *structType, uintptr_t layoutFlags) {
    ValueWitnessTable **slot = (ValueWitnessTable **)structType - 1;
    if (layoutFlags & IsVWTMutable) return *slot;
    // Metadata memory is permanent; so is the copy.
    ValueWitnessTable *copy = malloc(sizeof *copy);
    memcpy(copy, *slot, sizeof *copy);
    *slot = copy;
    return copy;
}

__attribute__((visibility("default")))
void swift_initRawStructMetadata(void *structType, uintptr_t layoutFlags, const TypeLayout *like, int32_t count) {
    ValueWitnessTable *vwt = mutableTable(structType, layoutFlags);
    size_t size = like->size, stride = like->stride;
    if (count >= 0) {
        stride *= (size_t)count;
        size = stride;
    }
    vwt->size = size;
    vwt->stride = stride;
    // ValueWitnessFlags().withAlignmentMask().withCopyable(false).withBitwiseTakable(true).withBitwiseBorrowable(false)
    vwt->flags = (like->flags & AlignmentMask) | IsNonCopyable | IsNonBitwiseBorrowable;
    vwt->extraInhabitantCount = like->extraInhabitantCount;
}

__attribute__((visibility("default")))
void swift_initRawStructMetadata2(void *structType, uintptr_t layoutFlags, const TypeLayout *like, intptr_t count,
                                  uintptr_t rawFlags) {
    ValueWitnessTable *vwt = mutableTable(structType, layoutFlags);
    size_t size = like->size, stride = like->stride;
    if (rawFlags & RawIsArray) {
        stride *= (size_t)(count > 0 ? count : 0);
        size = stride;
    }
    uint32_t flags = (like->flags & AlignmentMask) | IsNonCopyable;   // bitwise takable unless movesAsLike
    if ((rawFlags & RawMovesAsLike) && (like->flags & IsNonBitwiseTakable)) flags |= IsNonBitwiseTakable;
    if (!(rawFlags & RawBitwiseBorrowable)) flags |= IsNonBitwiseBorrowable;
    if (rawFlags & RawIsNonPOD) flags |= IsNonPOD;
    // Same comparison as the Swift runtime (size against the buffer's word count).
    if (size <= NumWords_ValueBuffer) {
        if (like->flags & IsNonInline) flags |= IsNonInline;
    } else {
        flags |= IsNonInline;
    }
    vwt->size = size;
    vwt->stride = stride;
    vwt->flags = flags;
    vwt->extraInhabitantCount = like->extraInhabitantCount;
}
