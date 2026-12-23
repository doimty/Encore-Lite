// Pure lookup for the development build. Never load a library, inspect a
// process, or modify the client. Only compiled-in SDK pairs are eligible.
#pragma once
#include <stdint.h>
#include <stddef.h>
#include <string.h>
#include "../common/ApplicationPath.h"

namespace encore16 {
struct Export {
    const char* provider;
    const char* symbol;
    const char* source;
};
static constexpr const char* sharedPath = "/usr/lib/EncoreApps16.dylib";
static constexpr const char* foundation = "/System/Library/Frameworks/Foundation.framework/Foundation";
static constexpr const char* swiftCore = "/usr/lib/swift/libswiftCore.dylib";
static constexpr const char* staticStorage = "_$ss20__StaticArrayStorageCN";
static constexpr const char* arrayBridge = "_$sSa10FoundationE19_bridgeToObjectiveCSo7NSArrayCyF";
static constexpr Export catalog[] = {
#include "SDK16Routes.inc"
};
static constexpr size_t count = sizeof(catalog) / sizeof(Export);

inline const char* sourceFor(const char* provider, const char* symbol) {
    if (!provider || !symbol) return nullptr;
    size_t first = 0, end = count;
    while (first < end) {
        const size_t index = first + (end - first) / 2;
        const Export& key = catalog[index];
        int result = strcmp(provider, key.provider);
        if (!result) result = strcmp(symbol, key.symbol);
        if (!result) return key.source;
        if (result < 0) end = index;
        else first = index + 1;
    }
    return nullptr;
}

inline bool supports(const char* provider, const char* symbol) {
    return sourceFor(provider, symbol) != nullptr;
}

inline bool eligible(const char* mainImage, const char* image, uint32_t minimum) {
    if (!image || minimum < (17u << 16) || !encore_application_path(mainImage)) return false;
    // The kernel and the framework loader can use different spellings for
    // the same application container. Only normalize the /private/var alias.
    if (!strncmp(mainImage, "/private/var/", 13)) mainImage += 8;
    if (!strncmp(image, "/private/var/", 13)) image += 8;
    if (!strcmp(mainImage, image)) return true;
    // Only a bundled framework executable from the same application.
    const char* tail = strrchr(mainImage, '/');
    const size_t prefix = static_cast<size_t>(tail - mainImage);
    if (strncmp(image, mainImage, prefix)) return false;
    const char* relative = image + prefix;
    constexpr char folder[] = "/Frameworks/";
    if (strncmp(relative, folder, sizeof(folder)-1)) return false;
    const char* bundle = relative + sizeof(folder)-1;
    const char* slash = strchr(bundle, '/');
    constexpr char suffix[] = ".framework";
    if (!slash || slash - bundle <= static_cast<ptrdiff_t>(sizeof(suffix)-1)
            || memcmp(slash - (sizeof(suffix)-1), suffix, sizeof(suffix)-1)) return false;
    const size_t length = slash - bundle - (sizeof(suffix)-1);
    return strlen(slash + 1) == length && !memcmp(bundle, slash + 1, length)
        && !strchr(slash + 1, '/') && strcmp(slash + 1, ".") && strcmp(slash + 1, "..");
}
} // namespace encore16
