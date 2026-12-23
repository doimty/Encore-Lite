// Diagnostic only (never shipped in EncoreApps16): finds where NULL type metadata
// enters SwiftUI on iOS 16. Load with `rewrite_installed.py --extra-dylib
// /usr/lib/encore-nulltrace.dylib`; output goes to /private/var/tmp/nulltrace.txt.
//
//  * generic metadata requested with a NULL type argument, with a short backtrace
//  * associated-conformance lookups on `()` (a missing type standing in for a View)
//  * opaque-type lookups that return NULL
//
// Hooks use ElleKit (MSHookFunction). swift_getGenericMetadata's exported entry is a
// single branch, too short to patch, so the hook goes on the instruction after it.
#include <dlfcn.h>
#include <fcntl.h>
#include <mach-o/dyld.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>

typedef struct { const void *value; size_t state; } MetadataResponse;
static const char *emptyTuple;  // `()` metadata, resolved from libswiftCore at install

static void line(const char *what, const void *address, const char *detail) {
    int fd = open("/private/var/tmp/nulltrace.txt", O_WRONLY | O_CREAT | O_APPEND, 0644);
    if (fd < 0) return;
    Dl_info di; const char *image = "?"; unsigned long offset = 0;
    if (dladdr(address, &di) && di.dli_fname) {
        const char *b = strrchr(di.dli_fname, '/'); image = b ? b + 1 : di.dli_fname;
        offset = (unsigned long)((const char *)address - (const char *)di.dli_fbase);
    }
    dprintf(fd, "[%d] %s %s+0x%lx %s\n", getpid(), what, image, offset, detail ? detail : "");
    close(fd);
}

static void describe(const void *md, char *out, size_t cap, int depth) {
    size_t used = strlen(out);
    if (!md) { snprintf(out + used, cap - used, "NULL"); return; }
    uintptr_t kind = *(const uintptr_t *)md;
    if (kind == 0x200 || kind == 0x201 || kind == 0x202) {
        const uint32_t *d = *(const uint32_t *const *)((const char *)md + 8);
        snprintf(out + used, cap - used, "%s", (const char *)(d + 2) + (int32_t)d[2]);
        if ((d[0] & 0x80) && depth > 0) {
            const uint16_t *h = (const uint16_t *)(d + 9);
            unsigned n = h[2] > 4 ? 4 : h[2];
            snprintf(out + strlen(out), cap - strlen(out), "<");
            for (unsigned i = 0; i < n; i++) {
                if (i) snprintf(out + strlen(out), cap - strlen(out), ",");
                describe(((const void *const *)((const char *)md + 16))[i], out, cap, depth - 1);
            }
            snprintf(out + strlen(out), cap - strlen(out), ">");
        }
    } else snprintf(out + used, cap - used, "kind%lx", (unsigned long)kind);
}

static void reportNullArguments(const void *const *args, const void *desc, const void *caller) {
    const uint32_t *d = desc;
    unsigned kind = d ? d[0] & 0x1f : 0;
    if (!args || (kind != 17 && kind != 18) || !(d[0] & 0x80)) return;  // struct or enum
    const uint16_t *h = (const uint16_t *)(d + 9);
    if (h[2] == 0 || h[2] > 16) return;
    for (unsigned i = 0; i < h[2]; i++) if (!args[i]) {
        char text[300]; snprintf(text, sizeof text, "arg%u of %s", i, (const char *)(d + 2) + (int32_t)d[2]);
        line("NULL-argument", caller, text);
        void **fp = __builtin_frame_address(0);
        for (int n = 0; n < 10 && fp; n++) { line("  from", fp[1], NULL); void **next = fp[0]; if (next <= fp) break; fp = next; }
        return;
    }
}

static MetadataResponse (*originalGeneric)(size_t, const void *const *, const void *);
static MetadataResponse genericHook(size_t request, const void *const *args, const void *desc) {
    reportNullArguments(args, desc, __builtin_return_address(0));
    return originalGeneric(request, args, desc);
}

static const void *(*originalConformance)(void *, const void *, const void *, const void *, const void *);
static const void *conformanceHook(void *table, const void *type, const void *assoc, const void *base, const void *req) {
    const void *r = originalConformance(table, type, assoc, base, req);
    if (emptyTuple && assoc == emptyTuple + sizeof(void *)) {
        char text[300] = "conforming="; describe(type, text, sizeof text, 3);
        line("conformance-on-()", __builtin_return_address(0), text);
    }
    return r;
}

static MetadataResponse (*originalOpaque)(size_t, const void *const *, const void *, unsigned);
static MetadataResponse opaqueHook(size_t request, const void *const *args, const void *desc, unsigned index) {
    MetadataResponse r = originalOpaque(request, args, desc, index);
    if (!r.value) { char text[64]; snprintf(text, sizeof text, "index %u descriptor at", index); line("opaque-NULL", desc, text); }
    return r;
}

__attribute__((constructor))
static void install(void) {
    void *ek = dlopen("/usr/lib/libellekit.dylib", RTLD_LAZY);
    void *core = dlopen("/usr/lib/swift/libswiftCore.dylib", RTLD_LAZY | RTLD_NOLOAD);
    void (*hook)(void *, void *, void **) = ek ? (void (*)(void *, void *, void **))dlsym(ek, "MSHookFunction") : NULL;
    if (!hook || !core) return;
    emptyTuple = dlsym(core, "$sytN");
    void *generic = dlsym(core, "swift_getGenericMetadata");
    if (generic) hook((char *)generic + 4, genericHook, (void **)&originalGeneric);
    void *conformance = dlsym(core, "swift_getAssociatedConformanceWitness");
    if (conformance) hook(conformance, conformanceHook, (void **)&originalConformance);
    void *opaque = dlsym(core, "swift_getOpaqueTypeMetadata");
    if (opaque) hook(opaque, opaqueHook, (void **)&originalOpaque);
    line("installed", (void *)install, NULL);
}
