// Run in a disposable command-line client, never in a user app.
// Check whether EmptyView's conformance is visible across SwiftUI providers.
#include <dlfcn.h>
#include <stdio.h>
int main(void) {
    const char *paths[] = {"/usr/lib/encore27/SwiftUI.framework/SwiftUI",
                           "/System/Library/Frameworks/SwiftUI.framework/SwiftUI"};
    const char *labels[] = {"modern", "system"};
    void *type[2], *protocol[2];
    for (int i = 0; i < 2; i++) {
        void *handle = dlopen(paths[i], RTLD_LAZY | RTLD_LOCAL);
        if (!handle) { fprintf(stderr, "%s\n", dlerror()); return 1; }
        type[i] = dlsym(handle, "$s7SwiftUI9EmptyViewVN");
        protocol[i] = dlsym(handle, "$s7SwiftUI4ViewMp");
        if (!type[i] || !protocol[i]) return 2;
    }
    void *core = dlopen("/usr/lib/swift/libswiftCore.dylib", RTLD_LAZY);
    if (!core) return 3;
    const void *(*lookup)(const void *, const void *) = dlsym(core, "swift_conformsToProtocol");
    if (!lookup) return 4;
    printf("same protocol: %d, same type: %d\n", protocol[0] == protocol[1], type[0] == type[1]);
    int failures = 0;
    for (int i = 0; i < 2; i++) {
        for (int j = 0; j < 2; j++) {
            int found = lookup(type[i], protocol[j]) != NULL;
            printf("%s EmptyView -> %s View: %d\n", labels[i], labels[j], found);
            if (i == j && !found) failures++;
        }
    }
    return failures ? 5 : 0;
}
