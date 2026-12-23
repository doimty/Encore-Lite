// The shared compatibility library a rewritten image links: EncoreApps16 (iOS 16 SwiftUI path) or
// EncoreModern16 (EncoreModern path, iOS 27 SwiftUI under /usr/lib/encore27). Load-time fixups in this
// library act only on images that link one of them.
#pragma once
#include <stdbool.h>
#include <stdint.h>
#include <string.h>

static inline bool encoreIsCompatLibrary(const char *path) {
    return !strcmp(path, "/usr/lib/EncoreApps16.dylib") || !strcmp(path, "/usr/lib/EncoreModern16.dylib") ||
           !strcmp(path, "@loader_path/EncoreApps16.dylib") || !strcmp(path, "@loader_path/EncoreModern16.dylib");
}

// EncoreModern: registers a relinked image's method-list selector slots (shims/modern/runtime/ModernImages.c).
// Callbacks that may realize an image's classes call it first; absent from the iOS 16 SwiftUI build.
struct mach_header;
extern void encoreRegisterSelectorSlots(const struct mach_header *mh, intptr_t slide) __attribute__((weak_import));
static inline void encorePrepareImage(const struct mach_header *mh, intptr_t slide) {
    if (encoreRegisterSelectorSlots) encoreRegisterSelectorSlots(mh, slide);
}
