#include <objc/runtime.h>
#include <stdlib.h>
#include <stdint.h>
#include <stdbool.h>
#include <string.h>

extern void *swift_allocObject(const void *type, size_t requiredSize, size_t alignMask);

// See SwiftShims/KeyPath.h. The object owns one trivial component, with a
// word-aligned buffer header following the optional KVC name pointer.
void *__attribute__((swiftcall)) encoreNewStoredPath(Class type, uint32_t offset, bool isClass) {
    size_t base = class_getInstanceSize(type);
    if (base != 3 * sizeof(void *) || offset > 0x007ffffc) abort();
    unsigned char *kp = swift_allocObject(type, base + 12, 7);
    memset(kp + 2*sizeof(void *), 0, sizeof(void *) + 12);
    uint32_t header = 0x80000004u;
    uint32_t component = ((isClass ? 3u : 1u) << 24) | offset;
    memcpy(kp + base, &header, 4);
    memcpy(kp + base + 8, &component, 4);
    return kp;
}
