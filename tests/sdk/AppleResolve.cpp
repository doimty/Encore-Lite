// Internal unit test of Apple's open source dyld4 resolver. The operating
// system loads this program normally. Tests only read this process's own
// headers and the named providers. No input, fixups, app loading or writes.
#include "DyldRuntimeState.h"
#include "JustInTimeLoader.h"
#include "SDK16.h"
#include <mach-o/dyld.h>
#include <mach-o/ldsyms.h>
#include <mach-o/getsect.h>
#include <mach-o/dyld_priv.h>
#include <dlfcn.h>
#include <stdio.h>
#include <string.h>
using namespace dyld4;
using dyld3::MachOFile;

#define SAMPLE_BUNDLE "/var/containers/Bundle/Application/01234567-89AB-CDEF-0123-456789ABCDEF/Example.app"
#define SAMPLE SAMPLE_BUNDLE "/Example"
#define REQUIRE(c) do { if (!(c)) { fprintf(stderr, "Failed at line %d: %s\n", __LINE__, #c); return 1; } } while (0)

static const MachOFile *image(const char *path) {
    for (uint32_t i=0; i<_dyld_image_count(); ++i) {
        const char *name = _dyld_get_image_name(i);
        if (name && !strcmp(name, path)) return (const MachOFile *)_dyld_get_image_header(i);
    }
    return nullptr;
}

// Compare against the exact exporter. A shared re-export can resolve to
// another image when two Swift overlays define the same symbol.
static uintptr_t expectedAddress(const char *path, const char *symbol) {
    void *handle = dlopen(path, RTLD_NOLOAD | RTLD_NOW | RTLD_FIRST);
    if (!handle) return 0;
    auto address = (uintptr_t)dlsym(handle, symbol + 1);
    dlclose(handle);
    return address;
}

static int ordinal(const Loader *client, RuntimeState& state, const Loader *provider) {
    for (unsigned i=0; i<client->dependentCount(); ++i) {
        if (client->dependent(state, i) == provider) return (int)i + 1;
    }
    return 0;
}

int main() {
    setbuf(stdout, nullptr);
    const char *core = "/usr/lib/swift/libswiftCore.dylib";
    const char *intents = "/System/Library/Frameworks/AppIntents.framework/AppIntents";
    REQUIRE(dlopen("/usr/lib/swift/libswiftObservation.dylib", RTLD_NOW | RTLD_LOCAL));
    void *shared = dlopen(encore16::sharedPath, RTLD_NOW | RTLD_NOLOAD | RTLD_FIRST);
    REQUIRE(shared);
    REQUIRE(image(core));
    REQUIRE(image(intents));
    Dl_info info{};
    REQUIRE(dladdr(dlsym(shared, encore16::staticStorage + 1), &info));
    REQUIRE(info.dli_fname && !strcmp(info.dli_fname, encore16::sharedPath));
    const auto *sharedImage = (const MachOFile *)info.dli_fbase;
    REQUIRE(sharedImage);
    auto *header = (const MachOFile *)&_mh_execute_header;
    REQUIRE(header && header->isMainExecutable());
    size_t size = 0;
    SyscallDelegate sys;
    sys._dyldCache = (const DyldSharedCache*)_dyld_get_shared_cache_range(&size);
    REQUIRE(sys._dyldCache && size);
    sys._commPageFlags.forceRODataConst = 1;
    KernelArgs args(header, {SAMPLE}, {}, {"executable_path=" SAMPLE});
    auto& alloc = lsl::Allocator::persistentAllocator();
    ProcessConfig config(&args, sys, alloc);
    REQUIRE(config.process.platform == dyld3::Platform::iOS);
    REQUIRE(config.process.mainExecutableMinOSVersion == 18u << 16);
    REQUIRE(config.dyldCache.addr == sys._dyldCache);
    REQUIRE(!strcmp(config.process.mainExecutablePath, SAMPLE));
    RuntimeState state(config, alloc);
    auto *client = JustInTimeLoader::makeJustInTimeLoader(state, header, SAMPLE);
    state.setMainLoader(client);
    auto *swift = JustInTimeLoader::makeJustInTimeLoader(state, image(core), core);
    auto *ai = JustInTimeLoader::makeJustInTimeLoader(state, image(intents), intents);
    // Build descriptors only for public dependencies already loaded in this test.
    const char *overlays[] = {"CoreGraphics", "Network", "UIKit", "PhotosUI", "HealthKit"};
    for (auto overlay : overlays) {
        char path[160];
        snprintf(path, sizeof(path), "/usr/lib/swift/libswift%s.dylib", overlay);
        REQUIRE(image(path));
        JustInTimeLoader::makeJustInTimeLoader(state, image(path), path);
    }
    const char *previous = nullptr;
    for (const auto& key : encore16::catalog) {
        if (previous && !strcmp(previous, key.provider)) continue;
        previous = key.provider;
        if (!strcmp(previous, core) || !strcmp(previous, intents)) continue;
        if (!image(previous)) fprintf(stderr, "Provider absent: %s\n", previous);
        REQUIRE(image(previous));
        JustInTimeLoader::makeJustInTimeLoader(state, image(previous), previous);
    }
    REQUIRE(!client->dylibInDyldCache && swift->dylibInDyldCache && ai->dylibInDyldCache);
    Diagnostics diag;
    Loader::LoadOptions options;
    // This is a closed model. Do not look for or load any other libraries.
    options.finder = ^const Loader *(Diagnostics&,dyld3::Platform,const char*,const Loader::LoadOptions&) {
        return nullptr;
    };
    client->loadDependents(diag, state, options);
    REQUIRE(diag.noError());
    const int sc = ordinal(client, state, swift);
    const int ac = ordinal(client, state, ai);
    REQUIRE(sc > 0 && ac > 0);
    const char *storage = "_$ss20__StaticArrayStorageCN";
    const char *activity = "_$s10AppIntents18LiveActivityIntentMp";
    client->resolveSymbol(diag, state, sc, storage, false, false, nullptr);
    REQUIRE(diag.hasError() && diag.errorMessageContains(storage));
    diag.clearError();
    // Overlay routes must work even before a shared backport is registered.
    unsigned independent = 0;
    for (const auto& key : encore16::catalog) {
        if (!strcmp(key.source, encore16::sharedPath)) continue;
        const Loader *provider = nullptr;
        for (auto *loader : state.loaded)
            if (!strcmp(loader->path(), key.provider)) provider = loader;
        REQUIRE(provider);
        int index = ordinal(client, state, provider);
        REQUIRE(index > 0);
        auto resolved = client->resolveSymbol(diag, state, index, key.symbol, false, false, nullptr);
        REQUIRE(diag.noError() && resolved.targetLoader);
        REQUIRE(!strcmp(resolved.targetLoader->path(), key.source));
        ++independent;
    }
    REQUIRE(independent);
    printf("%u independent overlay bindings without the shared loader descriptor\n", independent);
    auto *backport = JustInTimeLoader::makeJustInTimeLoader(state, sharedImage, encore16::sharedPath);
    backport->loadDependents(diag, state, options);
    REQUIRE(diag.noError());
    auto resolve = [&](int index, const char *symbol, bool weak=false) {
        return client->resolveSymbol(diag, state, index, symbol, weak, false, nullptr);
    };
    REQUIRE(resolve(sc, "_swift_retain").targetLoader == swift && diag.noError());
    REQUIRE(Loader::resolvedAddress(state, resolve(sc, storage, true)) == 0 && diag.noError());
    resolve(ac, storage);
    REQUIRE(diag.hasError() && diag.errorMessageContains(storage));
    diag.clearError();
    printf("Apple dyld4 controls passed. Native, weak, wrong provider and absent backport verified.\n");
    for (auto name : { storage, activity }) {
        auto target = resolve(name == storage ? sc : ac, name);
        if (diag.hasError()) fprintf(stderr, "%s\n", diag.errorMessageCStr());
        REQUIRE(diag.noError() && target.targetLoader == backport);
        REQUIRE(Loader::resolvedAddress(state, target) == (uintptr_t)dlsym(shared, name+1));
        printf("Apple dyld4 resolved %s to the installed shared definition\n", name);
    }
    unsigned native = 0, adapted = 0, overlay = 0;
    int index = 0;
    previous = nullptr;
    for (const auto& key : encore16::catalog) {
        if (!previous || strcmp(previous, key.provider)) {
            previous = key.provider;
            index = 0;
            for (auto *loader : state.loaded) {
                if (!strcmp(loader->path(), previous)) index = ordinal(client, state, loader);
            }
            if (!index) fprintf(stderr, "No dependent ordinal for %s\n", previous);
            REQUIRE(index);
        }
        const auto target = resolve(index, key.symbol);
        if (diag.hasError()) fprintf(stderr, "%s\n", diag.errorMessageCStr());
        REQUIRE(diag.noError() && target.targetLoader);
        if (target.targetLoader == client->dependent(state, index - 1)) {
            ++native;
        } else {
            REQUIRE(!strcmp(target.targetLoader->path(), key.source));
            auto expected = expectedAddress(key.source, key.symbol);
            REQUIRE(expected && Loader::resolvedAddress(state, target) == expected);
            if (target.targetLoader == backport) ++adapted;
            else ++overlay;
        }
    }
    printf("Apple dyld4 checked %zu pairs: %u native, %u backports, %u overlays\n",
           encore16::count, native, adapted, overlay);
    // This executable does not import static storage, so Foundation keeps
    // its own bridge. The fixture below explicitly imports both.
    const Loader *foundation = nullptr;
    for (auto *loader : state.loaded) {
        if (!strcmp(loader->path(), encore16::foundation)) foundation = loader;
    }
    REQUIRE(foundation);
    int fd = ordinal(client, state, foundation);
    REQUIRE(fd > 0 && resolve(fd, encore16::arrayBridge).targetLoader == foundation && diag.noError());
    // Exercise the actual binding loop with a linker's complete import table
    // stored as non-executing fixture data. Never call applyFixups.
    unsigned long bytes = 0;
    const auto *fixture = (const MachOFile *)getsectiondata(
        &_mh_execute_header, "__DATA_CONST", "__sdkfixture", &bytes);
    REQUIRE(fixture && bytes >= sizeof(mach_header_64) && fixture->isDylib());
    auto *framework = JustInTimeLoader::makeJustInTimeLoader(state, fixture,
        SAMPLE_BUNDLE "/Frameworks/Fixture.framework/Fixture");
    framework->loadDependents(diag, state, options);
    REQUIRE(diag.noError());
    fd = ordinal(framework, state, foundation);
    REQUIRE(fd > 0);
    auto bridge = [&](bool weak, bool lazy) {
        return framework->resolveSymbol(diag, state, fd, encore16::arrayBridge, weak, lazy, nullptr);
    };
    REQUIRE(bridge(true, false).targetLoader == foundation && diag.noError());
    REQUIRE(bridge(false, true).targetLoader == foundation && diag.noError());
    REQUIRE(bridge(false, false).targetLoader == backport && diag.noError());
    printf("Static storage and Foundation array conversion paired only for the requesting fixture\n");
    __block size_t matched = 0;
    __block bool failed = false;
    auto *runtime = &state;
    framework->forEachBindTarget(diag, state, nullptr, false,
        ^(const Loader::ResolvedSymbol& target, bool& stop) {
            if (!target.targetLoader || !target.targetSymbolName ||
                target.kind != Loader::ResolvedSymbol::Kind::bindToImage ||
                !Loader::resolvedAddress(*runtime, target) ||
                Loader::resolvedAddress(*runtime, target) !=
                    expectedAddress(target.targetLoader->path(), target.targetSymbolName)) {
                failed = stop = true;
                return;
            }
            ++matched;
        }, ^(const Loader::ResolvedSymbol&, bool& stop) {
            failed = stop = true;
        });
    if (diag.hasError()) fprintf(stderr, "%s\n", diag.errorMessageCStr());
    REQUIRE(!failed && diag.noError() && matched == encore16::count + 1);
    printf("Apple dyld4 matched %zu chained targets in the framework fixture\n", matched);
    return 0;
}
