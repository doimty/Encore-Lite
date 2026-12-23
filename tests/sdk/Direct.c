#include <dlfcn.h>
#include <stdio.h>

extern const void *const refs[];
static const struct { const char *path, *symbol; } checks[] = {
#include "checks.inc"
};

int main(void) {
    size_t count = sizeof checks / sizeof *checks;
    for (size_t i = 0; i < count; ++i) {
        void *handle = dlopen(checks[i].path, RTLD_FIRST | RTLD_NOW | RTLD_NOLOAD);
        if (!handle || !refs[i] || refs[i] != dlsym(handle, checks[i].symbol)) {
            fprintf(stderr, "Binding mismatch for %s in %s\n", checks[i].symbol, checks[i].path);
            return 1;
        }
        dlclose(handle);
    }
    printf("%zu direct bindings matched loaded providers\n", count);
    return 0;
}
