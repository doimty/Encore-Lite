// Use iOS's own dyld to bind independently linked clients in this
// disposable process. No third-party app or loader memory is read or changed.
#include <dlfcn.h>
#include <mach-o/dyld.h>
#include <mach-o/loader.h>
#include <stdio.h>
#include <string.h>

// Check which whole-library re-exports iOS can follow for a symbol that
// has no entry in the provider's export trie. Only inspect our own images.
static int providerInfo(const char *path) {
    for (uint32_t i = 0; i < _dyld_image_count(); ++i) {
        const char *image = _dyld_get_image_name(i);
        if (!image || strcmp(image, path)) continue;
        const struct mach_header_64 *h = (const void *)_dyld_get_image_header(i);
        if (!h || h->magic != MH_MAGIC_64) return 1;
        const unsigned char *p = (const void *)(h + 1);
        const unsigned char *end = p + h->sizeofcmds;
        unsigned count = 0;
        for (uint32_t j = 0; j < h->ncmds; ++j) {
            const struct load_command *lc = (const void *)p;
            if (end - p < sizeof(*lc) || lc->cmdsize < sizeof(*lc) || lc->cmdsize > end - p) return 2;
            if (lc->cmd == LC_REEXPORT_DYLIB) {
                const struct dylib_command *d = (const void *)p;
                if (lc->cmdsize < sizeof(*d) || d->dylib.name.offset >= lc->cmdsize) return 3;
                const char *name = (const char *)p + d->dylib.name.offset;
                if (!memchr(name, 0, lc->cmdsize - d->dylib.name.offset)) return 4;
                printf("  re-exports %s\n", name);
                ++count;
            }
            p += lc->cmdsize;
        }
        printf("%s cached=%s reexports=%u\n", path, (h->flags & MH_DYLIB_IN_CACHE) ? "yes" : "no", count);
        return 0;
    }
    return 5;
}

static int exerciseProvider(const char *name, const char *symbol, void *provider) {
    char filename[96];
    void *implementation = dlsym(provider, symbol);
    if (!implementation) {
        fprintf(stderr, "Missing provider symbol %s\n", symbol);
        return 1;
    }
    const char *variants[] = {"required", "weak", "reexport"};
    for (int i = 0; i < 3; ++i) {
        snprintf(filename, sizeof filename, "@loader_path/%s-%s.dylib", name, variants[i]);
        void *client = dlopen(filename, RTLD_NOW | RTLD_LOCAL | RTLD_FIRST);
        if (!client) {
            const char *message = dlerror();
            if (i != 0 || !message || !strstr(message, symbol) || !strstr(message, name)) {
                fprintf(stderr, "Unexpected %s failure: %s\n", filename, message ? message : "no error");
                return 2;
            }
            printf("%s required: rejected by stock loader despite global definition\n", name);
            continue;
        }
        const void *const *reference = dlsym(client, "sdkReference");
        if (!reference || *reference != (i == 1 ? NULL : implementation)) {
            fprintf(stderr, "Unexpected reference in %s\n", filename);
            return 3;
        }
        printf("%s %s: %s\n", name, variants[i], *reference ? "bound to shared definition" : "null");
        dlclose(client);
    }
    return 0;
}

static int exercise(const char *name, const char *symbol) {
    return exerciseProvider(name, symbol, RTLD_DEFAULT);
}

int main(void) {
    void *obs = dlopen("/usr/lib/swift/libswiftObservation.dylib", RTLD_NOW | RTLD_GLOBAL);
    if (!obs || !dlopen("/usr/lib/EncoreApps16.dylib", RTLD_NOLOAD | RTLD_NOW)) {
        fprintf(stderr, "Observation dependency failed: %s\n", dlerror());
        return 1;
    }
    if (providerInfo("/usr/lib/swift/libswiftCore.dylib") ||
        providerInfo("/System/Library/Frameworks/AppIntents.framework/AppIntents") ||
        providerInfo("/System/Library/Frameworks/UIKit.framework/UIKit")) return 6;
    int core = exercise("libswiftCore", "$ss20__StaticArrayStorageCN");
    int intents = exercise("AppIntents", "$s10AppIntents18LiveActivityIntentMp");
    int discoverable = exercise("AppIntentsDiscoverable", "$s10AppIntents0A6IntentPAAE14isDiscoverableSbvgZ");
    if (discoverable) return discoverable;
    int ui = exercise("UIKit", "OBJC_CLASS_$_UIUpdateActionPhase");
    int accessibility = exercise("Accessibility", "$s13Accessibility01_A13NotificationsPAAE4postyyF");
    // A global lookup can select a different copy of the same symbol.
    void *overlay = dlopen("/usr/lib/swift/libswiftCoreGraphics.dylib", RTLD_NOW | RTLD_GLOBAL | RTLD_FIRST);
    if (!overlay) {
        fprintf(stderr, "CoreGraphics overlay failed: %s\n", dlerror());
        return 7;
    }
    int graphics = exerciseProvider("CoreGraphics", "$s12CoreGraphics14CGPathFillRuleO7evenOddyA2CmFWC", overlay);
    if (graphics) return graphics;
    void *uiOverlay = dlopen("/usr/lib/swift/libswiftUIKit.dylib", RTLD_NOW | RTLD_GLOBAL | RTLD_FIRST);
    if (!uiOverlay) {
        fprintf(stderr, "UIKit overlay failed: %s\n", dlerror());
        return 8;
    }
    int numeric = exerciseProvider("UIKitNumeric", "$s5UIKit01_A23NumericRawRepresentablePAAE1poiyxx_0C5ValueQztFZ", uiOverlay);
    if (numeric) return numeric;
    if (core) return core;
    if (intents) return intents;
    return ui ? ui : accessibility;
}
