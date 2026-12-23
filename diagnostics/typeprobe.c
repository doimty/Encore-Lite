// Diagnostic: resolve a mangled type name with symbolic references on the phone, outside its app.
//
//   typeprobe <spec>    spec lines:  load <dylib path>
//                                    name <hex bytes>          (starts a new name)
//                                    ref <pos> 02 <symbol>     (indirect context reference)
//                                    ref <pos> 0c <protocol>   (Swift 6 Objective-C protocol reference)
//                                    go <label>                (resolve the current name)
//                                    call <symbol>             (run a void(void) test entry of a loaded dylib)
//                                    access <symbol>           (call a type metadata accessor, no resolver involved)
//                                    sweep <image path part>   (resolve every associated type witness and field type
//                                                               of the image whose name has a pack or a newer operator)
//
// References are re-created next to the copied name: 0x02 points at a slot holding dlsym(symbol), 0x0c at the
// rel32 -> rel32 -> protocol slot chain the compiler emits. Uses the runtime entry points a rewritten app uses,
// so EncoreModern16 (load it first) translates exactly as in the app.
#include <dlfcn.h>
#include <mach-o/dyld.h>
#include <mach-o/getsect.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>

typedef const void *(*lookup_fn)(const char *, size_t, const void *, const void *const *);
struct type_name { const char *data; uintptr_t length; };

static const char *relative(const void *field) {
    int32_t offset = *(const int32_t *)field;
    return offset ? (const char *)field + offset : NULL;
}
static const char *indirectable(const void *field) {
    int32_t offset = *(const int32_t *)field;
    if (!offset) return NULL;
    const char *target = (const char *)field + (offset & ~1);
    return offset & 1 ? *(const char *const *)target : target;
}
// Length of a mangled name in an image (symbolic reference payloads may contain zero bytes).
static size_t mangled_length(const char *name) {
    size_t i = 0;
    while (name[i]) i += (unsigned char)name[i] <= 0x17 ? 5 : (unsigned char)name[i] <= 0x1f ? 9 : 1;
    return i;
}
// The operators iOS 16 cannot decode: QP Qp (packs), YK YA YT Yu YC, $ (integers).
static int newer_name(const char *name, size_t len) {
    for (size_t i = 0; i < len;) {
        unsigned char c = (unsigned char)name[i], n = i + 1 < len ? (unsigned char)name[i + 1] : 0;
        if (c <= 0x17) { i += 5; continue; }
        if (c == '$' || (c == 'Q' && (n == 'P' || n == 'p')) || (c == 'Y' && n && strchr("KATuC", n))) return 1;
        i++;
    }
    return 0;
}
static void print_name(const char *name, size_t len) {
    for (size_t i = 0; i < len; i++) {
        unsigned char c = (unsigned char)name[i];
        if (c <= 0x17) { printf("@"); i += 4; } else putchar(c);
    }
}
static const char *type_label(const void *type) {
    static char text[600];
    struct type_name (*describe)(const void *, int) = dlsym(RTLD_DEFAULT, "swift_getTypeName");
    if (!type) return "(nil)";
    struct type_name t = describe(type, 1);
    snprintf(text, sizeof text, "%.*s", (int)(t.length > 500 ? 500 : t.length), t.data);
    return text;
}

struct response { const void *value; size_t state; };

// Name behind an associated type slot of a witness table (low bit set, optionally 0xff-prefixed), or NULL.
static const char *witness_name(const void *slot) {
    if (!((uintptr_t)slot & 1)) return NULL;
    const char *name = (const char *)((uintptr_t)slot & ~(uintptr_t)1);
    return (unsigned char)*name == 0xff ? name + 1 : name;
}

// Metadata for a struct or enum descriptor. Generic ones are instantiated with Int or SwiftUI.EmptyView for each
// parameter when the only requirements are Swift protocols one of them conforms to; otherwise NULL.
static const void *sample_metadata(const char *type) {
    const void *(*conforms)(const void *, const void *) = dlsym(RTLD_DEFAULT, "swift_conformsToProtocol");
    uint32_t kind = *(const uint32_t *)type;
    void *accessor = (void *)relative(type + 12);
    if (!accessor) return NULL;
    if (!(kind & 0x80)) return ((struct response (*)(size_t))accessor)(0).value;
    if ((kind & 0x1f) == 16) return NULL;
    const char *header = type + 28;
    uint16_t params = *(const uint16_t *)(header + 8), requirements = *(const uint16_t *)(header + 10);
    if (!params || params > 8 || requirements > 8) return NULL;
    const unsigned char *descriptors = (const unsigned char *)header + 16;
    const char *requirement = (const char *)(((uintptr_t)descriptors + params + 3) & ~(uintptr_t)3);
    const void *candidates[] = {dlsym(RTLD_DEFAULT, "$sSiN"), dlsym(RTLD_DEFAULT, "$s7SwiftUI9EmptyViewVN")};
    const void *arguments[16] = {0};
    for (int i = 0; i < params; i++) if (descriptors[i] != 0x80) return NULL;   // key type parameters only
    static const char *const names[] = {"x", "q_", "q0_", "q1_", "q2_", "q3_", "q4_", "q5_"};
    for (int r = 0; r < requirements; r++) {
        uint32_t flags = *(const uint32_t *)(requirement + 12 * r);
        const char *subject = relative(requirement + 12 * r + 4);
        int index = -1;
        for (int i = 0; i < params; i++) if (subject && !strcmp(subject, names[i])) index = i;
        if ((flags & 0x1f) == 5) continue;                                      // suppressed Copyable/Escapable
        if ((flags & 0x3f) || index < 0 || (*(const int32_t *)(requirement + 12 * r + 8) & 2)) return NULL;
    }
    for (int i = 0; i < params; i++) {
        for (int c = 0; c < 2 && !arguments[i]; c++) {
            int fits = candidates[c] != NULL;
            for (int r = 0; fits && r < requirements; r++) {
                const char *record = requirement + 12 * r, *subject = relative(record + 4);
                if ((*(const uint32_t *)record & 0x1f) == 0 && !strcmp(subject, names[i]))
                    fits = conforms(candidates[c], indirectable(record + 8)) != NULL;
            }
            if (fits) arguments[i] = candidates[c];
        }
        if (!arguments[i]) return NULL;
    }
    int count = params;
    for (int r = 0; r < requirements; r++) {
        const char *record = requirement + 12 * r;
        uint32_t flags = *(const uint32_t *)record;
        if ((flags & 0x1f) || !(flags & 0x80)) continue;
        const char *subject = relative(record + 4);
        for (int i = 0; i < params; i++)
            if (!strcmp(subject, names[i])) arguments[count++] = conforms(arguments[i], indirectable(record + 8));
    }
    if (count != *(const uint16_t *)(header + 12)) return NULL;
    typedef struct response (*one)(size_t, const void *);
    typedef struct response (*two)(size_t, const void *, const void *);
    typedef struct response (*three)(size_t, const void *, const void *, const void *);
    typedef struct response (*many)(size_t, const void *const *);
    if (count == 1) return ((one)accessor)(0, arguments[0]).value;
    if (count == 2) return ((two)accessor)(0, arguments[0], arguments[1]).value;
    if (count == 3) return ((three)accessor)(0, arguments[0], arguments[1], arguments[2]).value;
    return ((many)accessor)(0, arguments).value;
}

// Metadata initializers and conformance instantiation can crash on their own on this OS: try in a child first.
static int survives(const char *type, const void *protocol) {
    const void *(*conforms)(const void *, const void *) = dlsym(RTLD_DEFAULT, "swift_conformsToProtocol");
    pid_t child = fork();
    if (child == 0) {
        const void *metadata = sample_metadata(type);
        if (metadata && protocol) conforms(metadata, protocol);
        _exit(0);
    }
    int status = 0;
    if (child > 0 && waitpid(child, &status, 0) == child && WIFSIGNALED(status)) {
        printf("metadata or conformance of %s crashes by itself (signal %d), not probed\n", relative(type + 8),
               WTERMSIG(status));
        return 0;
    }
    return 1;
}

static void sweep(const char *part) {
    const void *(*conforms)(const void *, const void *) = dlsym(RTLD_DEFAULT, "swift_conformsToProtocol");
    struct response (*witness)(size_t, const void *, const void *, const void *, const void *) =
        dlsym(RTLD_DEFAULT, "swift_getAssociatedTypeWitness");
    lookup_fn lookup = (lookup_fn)dlsym(RTLD_DEFAULT, "swift_getTypeByMangledNameInContext");
    for (uint32_t i = 0; i < _dyld_image_count(); i++) {
        const char *path = _dyld_get_image_name(i);
        if (!strstr(path, part)) continue;
        const struct mach_header_64 *header = (const struct mach_header_64 *)_dyld_get_image_header(i);
        int assoc = 0, assoc_failed = 0, fields = 0, fields_failed = 0, skipped = 0;
        unsigned long size = 0;
        const int32_t *records = (const int32_t *)getsectiondata(header, "__TEXT", "__swift5_proto", &size);
        for (size_t r = 0; records && r < size / 4; r++) {
            const char *conformance = (const char *)&records[r] + records[r];
            const char *protocol = indirectable(conformance);
            uint32_t flags = *(const uint32_t *)(conformance + 12);
            if (!protocol || !relative(protocol + 20) || (flags >> 3 & 7) > 1) continue;
            const char *type = relative(conformance + 4);
            if (type && (flags >> 3 & 7) == 1) type = *(const char *const *)type;
            if (!type) continue;
            uint32_t kind = *(const uint32_t *)type;
            if ((kind & 0x1f) < 16 || (kind & 0x1f) > 18) continue;
            uint32_t signature = *(const uint32_t *)(protocol + 12), count = *(const uint32_t *)(protocol + 16);
            const char *requirements = protocol + 24 + 12 * signature;
            if (!survives(type, protocol)) continue;
            const void *metadata = sample_metadata(type);
            const void *const *table = metadata ? conforms(metadata, protocol) : NULL;
            if (!table) continue;
            for (uint32_t q = 0; q < count; q++) {
                if ((*(const uint32_t *)(requirements + 8 * q) & 0xf) != 7) continue;
                const char *name = witness_name(table[q + 1]);
                if (!name) continue;   // already resolved
                size_t len = mangled_length(name);
                if (!newer_name(name, len)) continue;
                assoc++;
                printf("assoc %s : %s  [", type_label(metadata), relative(protocol + 8));
                print_name(name, len);
                printf("]\n");
                pid_t child = fork();
                if (child == 0) {
                    witness(0, table, metadata, requirements - 8, requirements + 8 * q);
                    _exit(0);
                }
                int status = 0;
                if (child > 0 && waitpid(child, &status, 0) == child && WIFSIGNALED(status)) {
                    printf("  -> CRASHED (signal %d, child pid %d)\n", WTERMSIG(status), child);
                    assoc_failed++;
                    continue;
                }
                struct response w = witness(0, table, metadata, requirements - 8, requirements + 8 * q);
                if (!w.value) assoc_failed++;
                printf("  -> %s\n", type_label(w.value));
            }
        }
        records = (const int32_t *)getsectiondata(header, "__TEXT", "__swift5_types", &size);
        for (size_t r = 0; records && r < size / 4; r++) {
            const char *type = (const char *)&records[r] + (records[r] & ~3);
            if (records[r] & 3) continue;
            uint32_t kind = *(const uint32_t *)type;
            const char *descriptor = relative(type + 16);
            if ((kind & 0x1f) < 16 || (kind & 0x1f) > 18 || !descriptor) continue;
            uint32_t n = *(const uint32_t *)(descriptor + 12);
            for (uint32_t k = 0; k < n; k++) {
                const char *name = relative(descriptor + 16 + 12 * k + 4);
                if (!name) continue;
                size_t len = mangled_length(name);
                if (!newer_name(name, len)) continue;
                const void *const *arguments = NULL;
                if (kind & 0x80) {
                    const void *const *metadata = survives(type, NULL) ? sample_metadata(type) : NULL;
                    if (!metadata) {
                        skipped++;
                        continue;
                    }
                    arguments = metadata + 2;
                }
                fields++;
                const void *result = lookup(name, len, type, arguments);
                if (!result) {
                    fields_failed++;
                    printf("field FAILED %s.%s [", relative(type + 8), relative(descriptor + 16 + 12 * k + 8));
                    print_name(name, len);
                    printf("]\n");
                } else if (getenv("PROBE_FIELDS"))
                    printf("field %s.%s -> %s\n", relative(type + 8), relative(descriptor + 16 + 12 * k + 8),
                           type_label(result));
            }
        }
        printf("sweep %s: associated types %d (%d failed), fields %d (%d failed), generic fields skipped %d\n",
               strrchr(path, '/') + 1, assoc, assoc_failed, fields, fields_failed, skipped);
    }
}

int main(int argc, char **argv) {
    setvbuf(stdout, NULL, _IONBF, 0);
    FILE *f = argc > 1 ? fopen(argv[1], "r") : NULL;
    if (!f) return 2;
    static char arena[1 << 20] __attribute__((aligned(16)));
    size_t used = 0;
    static char line[8192];
    char *name = NULL;
    size_t len = 0;
    while (fgets(line, sizeof line, f)) {
        line[strcspn(line, "\n")] = 0;
        char a[4096] = "", b[64] = "";
        if (!strncmp(line, "load ", 5)) {
            if (!dlopen(line + 5, RTLD_LAZY | RTLD_GLOBAL)) printf("load failed: %s\n", dlerror());
        } else if (!strncmp(line, "name ", 5)) {
            const char *hex = line + 5;
            len = strlen(hex) / 2;
            name = arena + used;
            for (size_t i = 0; i < len; i++) sscanf(hex + 2 * i, "%2hhx", (unsigned char *)&name[i]);
            name[len] = 0;
            used += (len + 16) & ~(size_t)15;
        } else if (!strncmp(line, "ref ", 4) && name) {
            size_t pos = 0;
            sscanf(line + 4, "%zu %63s %4095s", &pos, b, a);
            int32_t rel;
            if (!strcmp(b, "02")) {
                void **slot = (void **)(arena + used);
                used += 16;
                *slot = dlsym(RTLD_DEFAULT, a[0] == '_' ? a + 1 : a);
                if (!*slot) printf("  unresolved %s\n", a);
                rel = (int32_t)((char *)slot - (name + pos + 1));
            } else {
                void *(*get)(const char *) = dlsym(RTLD_DEFAULT, "objc_getProtocol");
                void **proto = (void **)(arena + used);
                int32_t *inner = (int32_t *)(arena + used + 8);
                used += 16;
                *proto = get(a);
                if (!*proto) printf("  no protocol %s\n", a);
                *inner = (int32_t)((char *)proto - (char *)inner);
                rel = (int32_t)((char *)inner - (name + pos + 1));
            }
            memcpy(name + pos + 1, &rel, 4);
        } else if (!strncmp(line, "conforms ", 9)) {   // conforms <metadata symbol> <protocol descriptor symbol>
            char m[4096], pr[4096];
            sscanf(line + 9, "%4095s %4095s", m, pr);
            const void *(*conforms)(const void *, const void *) = dlsym(RTLD_DEFAULT, "swift_conformsToProtocol");
            const void *type = dlsym(RTLD_DEFAULT, m + 1), *protocol = dlsym(RTLD_DEFAULT, pr + 1);
            printf("conforms %s %s: type=%p protocol=%p witness=%p\n", m, pr, type, protocol,
                   type && protocol ? conforms(type, protocol) : NULL);
        } else if (!strncmp(line, "call ", 5)) {
            void (*entry)(void) = dlsym(RTLD_DEFAULT, line + 5);
            if (entry) entry(); else printf("no entry %s\n", line + 5);
        } else if (!strncmp(line, "access ", 7)) {
            struct response (*access)(size_t) = dlsym(RTLD_DEFAULT, line + 7);
            if (access) printf("access %s -> %s\n", line + 7, type_label(access(0).value));
            else printf("no accessor %s\n", line + 7);
        } else if (!strncmp(line, "sweep ", 6)) {
            sweep(line + 6);
        } else if (!strncmp(line, "go ", 3) && name) {
            lookup_fn lookup = (lookup_fn)dlsym(RTLD_DEFAULT, "swift_getTypeByMangledNameInContext");
            const void *type = lookup(name, len, NULL, NULL);
            struct type_name (*describe)(const void *, int) = dlsym(RTLD_DEFAULT, "swift_getTypeName");
            struct type_name t = type ? describe(type, 1) : (struct type_name){"(nil)", 5};
            // Value witness table sits one word before the metadata; size is its ninth word.
            size_t size = type ? ((const size_t *)((const void *const *)type)[-1])[8] : 0;
            printf("%s: %p size=%zu %.*s\n", line + 3, type, size, (int)t.length, t.data);
        }
    }
    return 0;
}
