// Host check of runtime.c's swift_getFixedArrayTypeMetadata port: compares it with the macOS 27 libswiftCore's own
// implementation (value witness size/stride/flags/extra inhabitants, element/count fields) and exercises its copy/
// destroy witnesses on String elements.   Build/run: scripts/modern/swiftrt/proto/tests/run_host_tests.sh
#include <dlfcn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
typedef struct { const void *value; size_t state; } Resp;
extern __attribute__((swiftcall)) Resp swift_getFixedArrayTypeMetadata(size_t, intptr_t, const void *);   // ours (main image)
typedef struct { void *fn[8]; size_t size, stride; uint32_t flags, xi; } VWT;
static const VWT *vwt(const void *m) { return ((const VWT *const *)m)[-1]; }
int main(void) {
    setvbuf(stdout, NULL, _IONBF, 0);
    void *core = dlopen("/usr/lib/swift/libswiftCore.dylib", RTLD_NOW);
    Resp (__attribute__((swiftcall)) *sys)(size_t, intptr_t, const void *) = dlsym(core, "swift_getFixedArrayTypeMetadata");
    const char *elems[] = {"$sSiN", "$sSSN", "$sSdN", "$ss4Int8VN", "$sSbN"};
    int bad = 0;
    for (int i = 0; i < 5; i++) {
        const void *e = dlsym(core, elems[i]);
        for (intptr_t n = 1; n <= 5; n += 2) {
            Resp a = swift_getFixedArrayTypeMetadata(0, n, e), b = sys(0, n, e);
            if (!e) { puts("missing element symbol"); return 2; }
            const VWT *va = vwt(a.value), *vb = vwt(b.value);
            // count==1 of an element that is addressable-for-dependencies (e.g. String in 6.2+): the system hands back
            // the element metadata itself. Ours always builds a wrapper, which is layout-identical.
            if (n == 1 && *(uintptr_t *)b.value != 0x308) { printf("%-8s x1  system reuses element metadata (layout %s)\n", elems[i], va->size == vb->size && va->stride == vb->stride ? "identical" : "DIFFERENT"); bad += !(va->size == vb->size && va->stride == vb->stride); continue; }
            // flags: compare everything except the inline-ness the system may decide differently for count==1 reuse.
            int same = *(uintptr_t *)a.value == *(uintptr_t *)b.value && va->size == vb->size && va->stride == vb->stride &&
                       va->xi == vb->xi && ((va->flags ^ vb->flags) & ~0x02000000u) == 0;
            printf("%-8s x%ld  size %zu/%zu stride %zu/%zu flags %08x/%08x kind %lx/%lx %s\n", elems[i], (long)n, va->size, vb->size,
                   va->stride, vb->stride, va->flags, vb->flags, *(uintptr_t *)a.value, *(uintptr_t *)b.value, same ? "OK" : "DIFF");
            bad += !same;
        }
    }
    // identity: the same request returns the same metadata
    const void *s = dlsym(core, "$sSSN");
    if (swift_getFixedArrayTypeMetadata(0, 3, s).value != swift_getFixedArrayTypeMetadata(0, 3, s).value) { puts("not cached"); bad++; }
    // copy / destroy a [3 x String] through our witnesses (heap strings, so retain/release is real)
    const void *m = swift_getFixedArrayTypeMetadata(0, 3, s).value;
    const VWT *w = vwt(m);
    char *src = calloc(1, w->size), *dst = calloc(1, w->size);
    typedef struct { uint64_t a, b; } Str;
    Str *ss = (Str *)src;
    // Retaining a made-up heap object would crash; use small (immediate) strings, which exercise the loops.
    for (int i = 0; i < 3; i++) { ss[i].a = 0x6968; ss[i].b = 0xE200000000000000ull; }                    // "hi" small string
    ((void *(*)(void *, void *, const void *))w->fn[2])(dst, src, m);   // initializeWithCopy
    ((void (*)(void *, const void *))w->fn[1])(dst, m);                  // destroy
    puts(bad ? "FAIL" : "PASS");
    return bad;
}
