// Exercise the shared fallback against real provider handles, in this test
// program alone. No app code or data is opened. The mock Loader calls dlsym
// with RTLD_FIRST. This is not a replacement for an end-to-end launch.
#include <dlfcn.h>
#include <stdio.h>
#include <assert.h>
#include "SDK16.h"

namespace dyld3 { enum class Platform { iOS, macOS }; }
static constexpr char mainPath[] =
    "/var/containers/Bundle/Application/01234567-89AB-CDEF-0123-456789ABCDEF/Example.app/Example";
struct Diagnostics {
    bool ok;
    bool noError() const { return ok; }
};
struct Loader;
struct ResolvedSymbol {
    const Loader* targetLoader;
    const void* address;
};
struct State {
    struct {
        struct {
            const char* mainExecutablePath;
            uint32_t mainExecutableMinOSVersion;
            dyld3::Platform platform;
        } process;
        struct { uint32_t osVersion = 16u << 16; } dyldCache;
    } config;
    const Loader* loaded[2];
    void withLoadersReadLock(void (^body)()) const { body(); }
};
struct Loader {
    const char* filename;
    bool dylibInDyldCache;
    void* handle;
    bool neverUnload = true;
    const char* path() const { return filename; }
    enum Mode { staticLink };
    bool hasExportedSymbol(Diagnostics&, const State&, const char* symbol, Mode,
                           ResolvedSymbol* result, int* searches) const {
        ++*searches;
        if (handle && symbol[0] == '_') {
            if (void* p = dlsym(handle, symbol + 1)) {
                *result = {this, p};
                return true;
            }
        }
        return false;
    }
    ResolvedSymbol resolve(const State& state, const Loader* provider, const char* symbolName,
                           bool weakImport = false, bool lazyBind = false, bool buildingCache = false,
                           int libOrdinal = 1, bool valid = true) const {
        __block Diagnostics diag{valid};
        __block int alreadySearched = 0;
        ResolvedSymbol result = {provider, nullptr};
        if (provider->hasExportedSymbol(diag, state, symbolName, staticLink, &result, &alreadySearched))
            return result;
#include "SDK16.inc.cpp"
        return result;
    }
};

int main() {
    using namespace encore16;
    // Only the standard Observation library is loaded explicitly. Its
    // dependency must already have brought in the shared implementation.
    if (!dlopen("/usr/lib/swift/libswiftObservation.dylib", RTLD_NOW | RTLD_LOCAL)) {
        puts(dlerror());
        return 2;
    }
    const Loader shared = {sharedPath, false, dlopen(sharedPath, RTLD_NOLOAD | RTLD_NOW)};
    if (!shared.handle) { puts(dlerror()); return 3; }
    const Loader app = {mainPath, false, nullptr};
    const char* storage = "_$ss20__StaticArrayStorageCN";
    const char* core = "/usr/lib/swift/libswiftCore.dylib";
    const Loader swift = {core, true, dlopen(core, RTLD_NOW | RTLD_FIRST)};
    State state = {{{mainPath, 18u << 16, dyld3::Platform::iOS}, {}}, {&app, &shared}};
    assert(swift.handle);
    assert(app.resolve(state, &swift, "_swift_retain").targetLoader == &swift);
    assert(app.resolve(state, &swift, storage).targetLoader == &shared);
    assert(!app.resolve(state, &swift, storage, true).address);
    assert(!app.resolve(state, &swift, storage, false, true).address);
    assert(!app.resolve(state, &swift, storage, false, false, true).address);
    assert(!app.resolve(state, &swift, storage, false, false, false, -1).address);
    assert(!app.resolve(state, &swift, storage, false, false, false, 1, false).address);
    assert(!app.resolve(state, &swift, "_$s10AppIntents18LiveActivityIntentMp").address);
    assert(!swift.resolve(state, &swift, storage).address);
    State control = state;
    control.config.dyldCache.osVersion = 17u << 16;
    assert(!app.resolve(control, &swift, storage).address);
    control.config.dyldCache.osVersion = 0;
    assert(!app.resolve(control, &swift, storage).address);
    Loader temporary = shared;
    temporary.neverUnload = false;
    control = state;
    control.loaded[1] = &temporary;
    assert(!app.resolve(control, &swift, storage).address);
    control = state;
    control.config.process.mainExecutableMinOSVersion = 16u << 16;
    assert(!app.resolve(control, &swift, storage).address);
    control = state;
    control.loaded[1] = &swift;
    assert(!app.resolve(control, &swift, storage).address);
    control = state;
    control.config.process.platform = dyld3::Platform::macOS;
    assert(!app.resolve(control, &swift, storage).address);
    printf("Native precedence, provider, missing library, platform and scope controls passed\n");

    Loader provider = {nullptr, true, nullptr};
    Loader overlay = {nullptr, true, nullptr};
    unsigned original = 0, matched = 0, missing = 0, direct = 0;
    for (auto& key : catalog) {
        if (!provider.filename || strcmp(key.provider, provider.filename)) {
            provider.filename = key.provider;
            provider.handle = dlopen(key.provider, RTLD_LOCAL | RTLD_NOW | RTLD_FIRST);
            if (!provider.handle) { puts(dlerror()); return 4; }
        }
        State routed = state;
        if (strcmp(key.source, sharedPath)) {
            if (!overlay.filename || strcmp(key.source, overlay.filename)) {
                if (overlay.handle) dlclose(overlay.handle);
                overlay.filename = key.source;
                overlay.handle = dlopen(key.source, RTLD_FIRST | RTLD_NOW | RTLD_NOLOAD);
                assert(overlay.handle);
            }
            // The shared library also re-exports these. Never substitute it
            // for an absent exact overlay in the closed test model.
            assert(!app.resolve(state, &provider, key.symbol).address);
            routed.loaded[1] = &overlay;
        }
        auto resolved = app.resolve(routed, &provider, key.symbol);
        if (!resolved.address) {
            if (missing < 5) printf("Missing: %s %s\n", key.provider, key.symbol);
            ++missing;
        } else if (resolved.targetLoader == &overlay) {
            ++direct;
        } else if (resolved.targetLoader == &shared) {
            ++matched;
        } else {
            ++original;
        }
    }
    printf("%zu pairs: native %u, fallback %u, overlay %u, missing %u\n", count, original, matched, direct, missing);
    return missing != 0;
}
