// `createDiscardingTaskGroup` (Swift 5.9) calls swift_taskGroup_initializeWithFlags, which iOS 16's runtime lacks.
// Make an ordinary group: finished Void children are kept until the group drains instead of being discarded.
#include <stddef.h>

typedef __attribute__((swiftcall)) void (*EncoreGroupInit)(void *group, const void *resultType);
extern __attribute__((swiftcall, weak_import)) void swift_taskGroup_initialize(void *group, const void *resultType);

__attribute__((visibility("default"), used, swiftcall))
void swift_taskGroup_initializeWithFlags(size_t flags, void *group, const void *resultType) {
    (void)flags;
    swift_taskGroup_initialize(group, resultType);
}
