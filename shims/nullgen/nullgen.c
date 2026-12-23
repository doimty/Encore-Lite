/*
 * nullgen: diagnostic interposer for swift_getGenericMetadata.
 *
 * When a generic metadata request is made with a NULL key argument, log the
 * generic type's name, the module, which argument slots are NULL, and the
 * image that made the call. Then forward the request unchanged, so behaviour
 * is otherwise identical. Log: /private/var/tmp/nullgen.log
 *
 * Generic, not app-specific: it reports any app's failing generic instantiation.
 *
 * Swift ABI offsets used (TargetTypeContextDescriptor and the generic header):
 *   +0  Flags u32         +4  Parent  i32 relative
 *   +8  Name    i32 rel   (C string)
 *   +20 GenericContextDescriptorHeader: NumParams u16, NumRequirements u16,
 *       NumKeyArguments u16 (+24), NumExtraArguments u16
 *   (measured on a struct descriptor; the header trails the 20-byte type descriptor)
 *
 * Opt-in dump: if /private/var/tmp/nullgen.dump exists at launch, a thread writes
 * each ChatGPT image to /private/var/tmp/decrypted/ with its FairPlay-encrypted
 * range replaced by the in-memory (decrypted) bytes.
 */
#include <dlfcn.h>
#include <fcntl.h>
#include <mach-o/dyld.h>
#include <mach-o/loader.h>
#include <pthread.h>
#include <stddef.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

extern const void *swift_getGenericMetadata(size_t request,
                                            const void *const *arguments,
                                            const void *description);

#define LOG_PATH "/private/var/tmp/nullgen.log"
/* Diagnostic switch: if this flag file exists at launch, NULL key arguments
 * (slots 1..n) are replaced with argument 0 before the call. This tests whether
 * the NULLs cause the crash. It is not a correct value; see the notes in the
 * README before relying on it. */
#define FILL_FLAG "/private/var/tmp/nullgen.fill"
static int g_fill = 0;
static unsigned g_fills = 0;
/* Trace switch: log every generic instantiation (not only NULL ones), so the
 * entries just before a crash name the type being instantiated. */
#define TRACE_FLAG "/private/var/tmp/nullgen.trace"
static int g_trace = 0;

/* NumKeyArguments from the generic header. The header position depends on the kind:
 * struct/enum: base header at +36 (after NumFields, FieldOffsetVectorOffset, and the
 *              instantiation-cache and pattern pointers). Measured on a struct with
 *              4 params and 5 requirements: NumKeyArguments = 9 at +40.
 * class:       base header at +52 (after the class-specific fields). Measured on a
 *              class with 1 param: NumKeyArguments = 1 at +56.
 * Reading +24 (as the first version did) returns NumFields or FieldOffsetVectorOffset. */
static uint16_t key_args_of(const void *desc) {
    uint32_t kind = *(const uint32_t *)desc & 0x1f;
    size_t base = (kind == 16) ? 52 : 36;
    return *(const uint16_t *)((const char *)desc + base + 4);
}

static const char *rel_target(const void *field) {
    int32_t v = *(const int32_t *)field;
    if (v == 0) return NULL;
    return (const char *)field + v;
}

/* "image+0xoffset" for a return address, or "?" when dladdr cannot place it. */
static void locate(const void *addr, char *buf, size_t len) {
    Dl_info info;
    if (addr && dladdr(addr, &info) && info.dli_fname) {
        snprintf(buf, len, "%s+0x%lx", info.dli_fname,
                 (unsigned long)((uintptr_t)addr - (uintptr_t)info.dli_fbase));
    } else {
        snprintf(buf, len, "?");
    }
}

static void describe_module(const void *desc, char *buf, size_t len) {
    buf[0] = 0;
    const char *name = rel_target((const char *)desc + 8);
    if (!name) { snprintf(buf, len, "?"); return; }
    snprintf(buf, len, "%s", name);
    /* Walk up to two parents for the module name. */
    const void *parent = rel_target((const char *)desc + 4);
    for (int depth = 0; parent && depth < 2; depth++) {
        const char *pname = rel_target((const char *)parent + 8);
        if (!pname) break;
        char tmp[512];
        snprintf(tmp, sizeof tmp, "%s.%s", pname, buf);
        snprintf(buf, len, "%s", tmp);
        parent = rel_target((const char *)parent + 4);
    }
}

static const void *nullgen_inner(size_t request,
                                 const void *const *arguments,
                                 const void *description) {
    if (g_trace && description) {
        char tmod[512];
        describe_module(description, tmod, sizeof tmod);
        const char *tname = rel_target((const char *)description + 8);
        FILE *tf = fopen(LOG_PATH, "a");
        if (tf) {
            fprintf(tf, "CALL type=%s.%s nkey=%u\n", tmod, tname ? tname : "?",
                    (unsigned)key_args_of(description));
            fclose(tf);
        }
    }
    if (description && arguments) {
        uint16_t nkey = key_args_of(description);
        if (nkey > 0 && nkey <= 64) {
            int nulls[64];
            int nnull = 0;
            for (int i = 0; i < nkey; i++) {
                if (arguments[i] == NULL) nulls[nnull++] = i;
            }
            if (nnull > 0) {
                char mod[512];
                describe_module(description, mod, sizeof mod);
                const char *name = rel_target((const char *)description + 8);
                /* Two levels of return address: the immediate caller and its caller. */
                const void *ret1 = __builtin_return_address(0);
                const void *ret2 = __builtin_return_address(1);
                char loc1[512], loc2[512];
                locate(ret1, loc1, sizeof loc1);
                locate(ret2, loc2, sizeof loc2);
                FILE *f = fopen(LOG_PATH, "a");
                if (f) {
                    fprintf(f, "NULLARG type=%s.%s nkey=%u null_slots=",
                            mod, name ? name : "?", (unsigned)nkey);
                    for (int i = 0; i < nnull; i++)
                        fprintf(f, "%s%d", i ? "," : "", nulls[i]);
                    fprintf(f, " caller=%s caller2=%s request=0x%zx\n",
                            loc1, loc2, request);
                    fclose(f);
                }
            }
        }
    }
    if (g_fill && description && arguments) {
        uint16_t nkey = key_args_of(description);
        static unsigned checks = 0;
        if (checks++ < 5) {
            FILE *f = fopen(LOG_PATH, "a");
            if (f) { fprintf(f, "FILLCHK nkey=%u a0=%p a1=%p a2=%p\n", (unsigned)nkey,
                             arguments[0], nkey > 1 ? arguments[1] : NULL, nkey > 2 ? arguments[2] : NULL); fclose(f); }
        }
        if (nkey > 1 && nkey <= 64 && arguments[0]) {
            const void *fixed[64];
            int changed = 0;
            memcpy(fixed, arguments, nkey * sizeof(void *));
            for (int i = 1; i < nkey; i++) {
                if (fixed[i] == NULL) { fixed[i] = arguments[0]; changed++; }
            }
            if (changed) {
                g_fills++;
                if (g_fills <= 50) {
                    FILE *f = fopen(LOG_PATH, "a");
                    if (f) { fprintf(f, "FILL #%u nkey=%u changed=%d\n", g_fills, (unsigned)nkey, changed); fclose(f); }
                }
                return swift_getGenericMetadata(request, fixed, description);
            }
        }
    }
    return swift_getGenericMetadata(request, arguments, description);
}

/* Return-value check: a generic instantiation that returns NULL is the value the
 * runtime then checks (the crash). Log each one with the type and its caller. */
const void *nullgen_getGenericMetadata(size_t request,
                                       const void *const *arguments,
                                       const void *description) {
    const void *res = nullgen_inner(request, arguments, description);
    if (res == NULL && description) {
        char mod[512];
        describe_module(description, mod, sizeof mod);
        const char *name = rel_target((const char *)description + 8);
        char loc[512];
        locate(__builtin_return_address(0), loc, sizeof loc);
        FILE *f = fopen(LOG_PATH, "a");
        if (f) {
            fprintf(f, "NULLRET type=%s.%s request=0x%zx caller=%s\n",
                    mod, name ? name : "?", request, loc);
            fclose(f);
        }
    }
    return res;
}

#define DUMP_FLAG "/private/var/tmp/nullgen.dump"
#define DUMP_DIR "/private/var/tmp/decrypted"
#define DUMP_CHUNK (1u << 20)

/* Stream one ChatGPT image to DUMP_DIR. The file is copied in 1 MB chunks, and
 * the encrypted range is overlaid from memory, so the decrypted bytes are read
 * through the mapped pages (the kernel decrypts them on access). */
static void dump_image(uint32_t idx) {
    const struct mach_header_64 *mh = (const struct mach_header_64 *)_dyld_get_image_header(idx);
    const char *path = _dyld_get_image_name(idx);
    if (!mh || !path || mh->magic != MH_MAGIC_64 || !strstr(path, "/ChatGPT.app/")) return;

    const uint8_t *p = (const uint8_t *)(mh + 1);
    struct encryption_info_command_64 *enc = NULL;
    size_t enc_off = 0;
    for (uint32_t i = 0; i < mh->ncmds; i++) {
        const struct load_command *lc = (const struct load_command *)p;
        if (lc->cmd == LC_ENCRYPTION_INFO_64) {
            enc = (struct encryption_info_command_64 *)lc;
            enc_off = (size_t)(p - (const uint8_t *)mh);
            break;
        }
        p += lc->cmdsize;
    }
    if (!enc || enc->cryptid == 0) return;

    FILE *in = fopen(path, "rb");
    if (!in) return;
    fseek(in, 0, SEEK_END);
    long size = ftell(in);
    fseek(in, 0, SEEK_SET);

    /* Name the output by its path inside the bundle, e.g. "Frameworks_ChatGPT.framework_ChatGPT",
     * so the main executable and the framework binary (both "ChatGPT") do not collide. */
    const char *rel = strstr(path, "/ChatGPT.app/");
    rel = rel ? rel + strlen("/ChatGPT.app/") : strrchr(path, '/');
    rel = rel && *rel == '/' ? rel + 1 : (rel ? rel : path);
    char name[512];
    snprintf(name, sizeof name, "%s", rel);
    for (char *c = name; *c; c++) if (*c == '/') *c = '_';
    char out_path[768];
    snprintf(out_path, sizeof out_path, "%s/%s", DUMP_DIR, name);
    FILE *out = fopen(out_path, "wb");
    uint8_t *chunk = malloc(DUMP_CHUNK);
    if (!out || !chunk) { if (out) fclose(out); fclose(in); free(chunk); return; }

    long pos = 0;
    while (pos < size) {
        size_t want = (size - pos) < (long)DUMP_CHUNK ? (size_t)(size - pos) : DUMP_CHUNK;
        if (fread(chunk, 1, want, in) != want) break;
        /* Overlay the encrypted range from memory. */
        long a = pos > (long)enc->cryptoff ? pos : (long)enc->cryptoff;
        long end_enc = (long)(enc->cryptoff + enc->cryptsize);
        long b = (pos + (long)want) < end_enc ? (pos + (long)want) : end_enc;
        if (a < b) memcpy(chunk + (a - pos), (const uint8_t *)mh + a, (size_t)(b - a));
        /* Clear cryptid in the load command (it lies in the first chunk). */
        long cid_off = (long)enc_off + 16;
        if (cid_off >= pos && cid_off + 4 <= pos + (long)want) {
            memset(chunk + (cid_off - pos), 0, 4);
        }
        fwrite(chunk, 1, want, out);
        pos += (long)want;
    }
    fclose(out);
    fclose(in);
    free(chunk);
}

static void *dump_thread(void *arg) {
    (void)arg;
    sleep(3); /* let the app finish loading before touching its pages */
    mkdir(DUMP_DIR, 0755);
    uint32_t n = _dyld_image_count();
    for (uint32_t i = 0; i < n; i++) dump_image(i);
    return NULL;
}

__attribute__((constructor)) static void nullgen_start(void) {
    g_fill = access(FILL_FLAG, F_OK) == 0;
    g_trace = access(TRACE_FLAG, F_OK) == 0;
    {
        FILE *f = fopen(LOG_PATH, "a");
        if (f) { fprintf(f, "INIT fill=%d\n", g_fill); fclose(f); }
    }
    if (access(DUMP_FLAG, F_OK) != 0) return;
    pthread_t t;
    if (pthread_create(&t, NULL, dump_thread, NULL) == 0) pthread_detach(t);
}

/* Crash-site anchor. swift_checkMetadataState receives the NULL at the crash. Log
 * every NULL it receives with the return address of its caller (the SwiftUI frame),
 * then forward the call unchanged. */
typedef struct {
    const void *value;
    size_t state;
} encore_metadata_response;

extern encore_metadata_response swift_checkMetadataState(size_t request, const void *type);

static encore_metadata_response nullgen_checkMetadataState(size_t request, const void *type) {
    if (type == NULL) {
        char loc1[512], loc2[512];
        locate(__builtin_return_address(0), loc1, sizeof loc1);
        locate(__builtin_return_address(1), loc2, sizeof loc2);
        FILE *f = fopen(LOG_PATH, "a");
        if (f) {
            fprintf(f, "CHECKNULL request=0x%zx caller=%s caller2=%s\n", request, loc1, loc2);
            fclose(f);
        }
    }
    return swift_checkMetadataState(request, type);
}

/* swift_getAssociatedTypeWitness returns NULL at the crash (it is the branch-island target
 * the crash path calls). Log each NULL with the protocol, the conforming type, and the
 * requirement index, then forward the call unchanged. */
extern const void *swift_getAssociatedTypeWitness(size_t request, void *const *wtable,
                                                  const void *conforming,
                                                  const void *reqBase, const void *assoc);

static const void *nullgen_getAssociatedTypeWitness(size_t request, void *const *wtable,
                                                    const void *conforming,
                                                    const void *reqBase, const void *assoc) {
    const void *res = swift_getAssociatedTypeWitness(request, wtable, conforming, reqBase, assoc);
    if (res == NULL) {
        char proto[512] = "?", conf[512] = "?";
        const void *conf_desc = wtable ? (const void *)wtable[0] : NULL;
        if (conf_desc) {
            const char *pdesc = rel_target(conf_desc);
            const char *pname = pdesc ? rel_target(pdesc + 8) : NULL;
            if (pname) snprintf(proto, sizeof proto, "%s", pname);
        }
        if (conforming) {
            const void *nd = *(const void *const *)((const char *)conforming + 8);
            const char *cname = nd ? rel_target((const char *)nd + 8) : NULL;
            if (cname) snprintf(conf, sizeof conf, "%s", cname);
        }
        long index = (reqBase && assoc) ? (long)(((const char *)assoc - (const char *)reqBase) / 8) : -1;
        FILE *f = fopen(LOG_PATH, "a");
        if (f) {
            fprintf(f, "ATWNULL proto=%s conforming=%s index=%ld wtable=%p\n",
                    proto, conf, index, (const void *)wtable);
            fclose(f);
        }
    }
    return res;
}

typedef struct {
    const void *replacement;
    const void *replacee;
} nullgen_interpose_t;

__attribute__((used, section("__DATA,__interpose")))
static const nullgen_interpose_t nullgen_interpose[] = {
    { (const void *)nullgen_getGenericMetadata, (const void *)swift_getGenericMetadata },
    { (const void *)nullgen_checkMetadataState, (const void *)swift_checkMetadataState },
    { (const void *)nullgen_getAssociatedTypeWitness, (const void *)swift_getAssociatedTypeWitness },
};
