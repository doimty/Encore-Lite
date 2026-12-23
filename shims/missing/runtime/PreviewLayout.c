// SwiftUI.PreviewLayout symbols that newer SDKs import from DeveloperToolsSupport. iOS 16 has them in SwiftUI,
// so forward to it. EncoreApps16 only (it loads iOS 16 SwiftUI; EncoreModern16 must not).
#include <dlfcn.h>
#include <stddef.h>
#include <stdint.h>

typedef struct { const void *metadata; size_t state; } MetadataResponse;
typedef __attribute__((swiftcall)) MetadataResponse (*MetadataAccessor)(size_t request);

static void *swiftUISymbol(const char *name) {
    void *handle = dlopen("/System/Library/Frameworks/SwiftUI.framework/SwiftUI", RTLD_LAZY | RTLD_NOLOAD);
    return handle ? dlsym(handle, name) : NULL;
}

__attribute__((swiftcall, visibility("default")))
MetadataResponse encorePreviewLayoutMetadata(size_t request) __asm__("_$s7SwiftUI13PreviewLayoutOMa");

__attribute__((swiftcall))
MetadataResponse encorePreviewLayoutMetadata(size_t request) {
    MetadataAccessor accessor = (MetadataAccessor)swiftUISymbol("$s7SwiftUI13PreviewLayoutOMa");
    if (accessor && accessor != encorePreviewLayoutMetadata) return accessor(request);
    return (MetadataResponse){NULL, 0};
}

// Resilient enum case tag, read by the client at run time.
__attribute__((visibility("default")))
int32_t encorePreviewLayoutSizeThatFits __asm__("_$s7SwiftUI13PreviewLayoutO12sizeThatFitsyA2CmFWC");

__attribute__((constructor))
static void loadPreviewLayoutTag(void) {
    const int32_t *tag = swiftUISymbol("$s7SwiftUI13PreviewLayoutO12sizeThatFitsyA2CmFWC");
    if (tag && tag != &encorePreviewLayoutSizeThatFits) encorePreviewLayoutSizeThatFits = *tag;
}
