// Compare each app import with the real Swift Darwin address in this process.
#include <dlfcn.h>
#include <errno.h>
#include <stdio.h>
#include <stdlib.h>

static void *resolve(void *darwin, void *overlay, const char *symbol) {
    void *expected = dlsym(darwin, symbol);
    if (!expected || dlsym(overlay, symbol) != expected) {
        fprintf(stderr, "Missing Darwin re-export %s\n", symbol);
        exit(2);
    }
    return expected;
}

int main(int argc, char **argv) {
    if (argc != 3) return 1;
    void *darwin = dlopen("/usr/lib/swift/libswiftDarwin.dylib", RTLD_LOCAL | RTLD_NOW);
    void *errors = dlopen(argv[1], RTLD_LOCAL | RTLD_NOW);
    void *streams = dlopen(argv[2], RTLD_LOCAL | RTLD_NOW);
    if (!darwin || !errors || !streams) return 2;
    resolve(darwin, errors, "$s6Darwin14POSIXErrorCodeO8rawValueACSgs5Int32V_tcfC");
    resolve(darwin, errors, "$s6Darwin14POSIXErrorCodeO8rawValues5Int32Vvg");
    resolve(darwin, errors, "$s6Darwin14POSIXErrorCodeOMn");
    int __attribute__((swiftcall)) (*getError)(void) =
        resolve(darwin, errors, "$s6Darwin5errnos5Int32Vvg");
    FILE *__attribute__((swiftcall)) (*getStderr)(void) =
        resolve(darwin, streams, "$s6Darwin6stderrSpySo7__sFILEVGvg");
    errno = EAGAIN;
    if (getError() != EAGAIN) return 3;
    errno = EDOM;
    if (getError() != EDOM || getStderr() != stderr) return 4;
    puts("All five app symbols resolve to Swift Darwin. errno and stderr tests passed.");
    return 0;
}
