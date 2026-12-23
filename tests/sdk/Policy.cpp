#include "SDK16.h"
#include <assert.h>
#include <stdio.h>

#define APP "/var/containers/Bundle/Application/12345678-90AB-CDEF-1234-567890ABCDEF/Example.app"
#define MAIN APP "/Example"

int main() {
    using namespace encore16;
    assert(eligible(MAIN, MAIN, 17u << 16));
    assert(eligible("/private" MAIN, MAIN, 18u << 16));
    assert(eligible(MAIN, "/private" APP "/Frameworks/Demo.framework/Demo", 18u << 16));
    assert(!eligible(MAIN, "/private/private" MAIN, 18u << 16));
    assert(!eligible(MAIN, "/private/../private" MAIN, 18u << 16));
    assert(eligible(MAIN, APP "/Frameworks/Demo.framework/Demo", 18u << 16));
    assert(!eligible(MAIN, APP "/Frameworks/Demo.framework/Other", 18u << 16));
    assert(!eligible(MAIN, APP "/Frameworks/Other.framework/../Demo", 18u << 16));
    assert(!eligible(MAIN, APP "/PlugIns/Widget.appex/Widget", 18u << 16));
    assert(!eligible(MAIN, APP "2/Frameworks/Demo.framework/Demo", 18u << 16));
    assert(!eligible("/usr/libexec/appstored", "/usr/libexec/appstored", 18u << 16));
    assert(!eligible(MAIN, MAIN, (17u << 16) - 1));
    assert(!eligible(MAIN, nullptr, 18u << 16));
    assert(!eligible(nullptr, MAIN, 18u << 16));
    const char* swift = "/usr/lib/swift/libswiftCore.dylib";
    const char* intents = "/System/Library/Frameworks/AppIntents.framework/AppIntents";
    assert(supports(swift, "_$ss20__StaticArrayStorageCN"));
    assert(supports(intents, "_$s10AppIntents18LiveActivityIntentMp"));
    assert(!supports(intents, "_$ss20__StaticArrayStorageCN"));
    assert(!supports(swift, "_$s10AppIntents18LiveActivityIntentMp"));
    assert(!supports(swift, "_swift_retain"));
    assert(!supports(nullptr, "x"));
    assert(!supports(swift, nullptr));
    for (auto& key : catalog) {
        assert(supports(key.provider, key.symbol));
        assert(!strncmp(key.symbol, "_$s", 3) || !strncmp(key.symbol, "_swift_", 7));
        assert(!supports("/usr/lib/libSystem.B.dylib", key.symbol));
    }
    printf("%zu exact provider tests passed\n", count);
}
