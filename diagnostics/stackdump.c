// Diagnostic only (never shipped in EncoreApps16): on SIGSEGV/SIGBUS, write the
// faulting thread's registers and 512 stack words to /private/var/tmp/stackdump.txt,
// with the main executable's slide so addresses map to the binary. Then restore
// the default action so the normal crash report is still produced.
#include <fcntl.h>
#include <mach-o/dyld.h>
#include <mach/mach.h>
#include <mach/mach_vm.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <sys/ucontext.h>
#include <unistd.h>
#include <string.h>
#include <dlfcn.h>
#include <pthread.h>

static void dump(int sig, siginfo_t *info, void *context) {
    int fd = open("/private/var/tmp/stackdump.txt", O_WRONLY | O_CREAT | O_TRUNC, 0644);
    if (fd >= 0) {
        ucontext_t *uc = context;
        _STRUCT_ARM_THREAD_STATE64 *ss = &uc->uc_mcontext->__ss;
        dprintf(fd, "sig %d far %p main_slide %lx\n", sig, info->si_addr,
                (unsigned long)_dyld_get_image_vmaddr_slide(0));
        void *(*lookUp)(const char *) = dlsym(RTLD_DEFAULT, "objc_lookUpClass");
        static const char *probe[] = {"HKStateOfMind", "VNInstanceMaskObservation", "UIGlassEffect", "WKJSHandle"};
        for (int i = 0; lookUp && i < 4; i++)
            dprintf(fd, "class %s %p\n", probe[i], lookUp(probe[i]));
        for (int i = 0; i < 29; i++)
            dprintf(fd, "x%d %llx\n", i, (unsigned long long)ss->__x[i]);
        dprintf(fd, "fp %llx lr %llx sp %llx pc %llx\n", (unsigned long long)ss->__fp,
                (unsigned long long)ss->__lr, (unsigned long long)ss->__sp,
                (unsigned long long)ss->__pc);
        uint64_t words[512];
        mach_vm_size_t got = 0;
        if (mach_vm_read_overwrite(mach_task_self(), ss->__sp, sizeof words,
                                   (mach_vm_address_t)words, &got) == KERN_SUCCESS) {
            for (unsigned i = 0; i < got / 8; i++)
                dprintf(fd, "sp+%03x %llx\n", i * 8, (unsigned long long)words[i]);
        }
        // Frame-pointer backtrace as image+offset.
        {
            uint64_t fp = ss->__fp, pcs[48]; int n = 0;
            pcs[n++] = ss->__pc; pcs[n++] = ss->__lr;
            for (int d = 0; d < 44 && fp; d++) {
                uint64_t frame[2]; mach_vm_size_t got2 = 0;
                if (mach_vm_read_overwrite(mach_task_self(), fp, 16, (mach_vm_address_t)frame, &got2)) break;
                pcs[n++] = frame[1]; if (frame[0] <= fp) break; fp = frame[0];
            }
            for (int i = 0; i < n; i++) {
                Dl_info di;
                if (dladdr((void *)(pcs[i] & 0x0000000fffffffffULL), &di) && di.dli_fname) {
                    const char *base = strrchr(di.dli_fname, '/');
                    dprintf(fd, "BT %d %s+0x%llx %s\n", i, base ? base + 1 : di.dli_fname,
                            (unsigned long long)((pcs[i] & 0x0000000fffffffffULL) - (uint64_t)di.dli_fbase), di.dli_sname ? di.dli_sname : "");
                } else dprintf(fd, "BT %d %llx\n", i, (unsigned long long)pcs[i]);
            }
        }
        // Objective-C class name of each pointer register's object, when readable.
        for (int r = 0; r < 29; r++) {
            uint64_t obj = ss->__x[r], isa = 0, data = 0, ro = 0, namep = 0;
            mach_vm_size_t n = 0;
            if (obj < 0x100000000ULL || obj > 0x2ffffffffULL) continue;
            if (mach_vm_read_overwrite(mach_task_self(), obj, 8, (mach_vm_address_t)&isa, &n)) continue;
            uint64_t cls = isa & 0x0000000ffffffff8ULL;
            if (!cls || mach_vm_read_overwrite(mach_task_self(), cls + 0x20, 8, (mach_vm_address_t)&data, &n)) {
                dprintf(fd, "OBJ x%d %llx isa %llx (unreadable class)\n", r, obj, isa); continue; }
            data &= 0x0000fffffffffff8ULL;
            uint32_t flags = 0;
            if (mach_vm_read_overwrite(mach_task_self(), data, 4, (mach_vm_address_t)&flags, &n)) continue;
            ro = data;
            if (flags & (1u << 31)) {  // RW_REALIZED: data is class_rw_t; ro is at +8 (maybe tagged)
                if (mach_vm_read_overwrite(mach_task_self(), data + 8, 8, (mach_vm_address_t)&ro, &n)) continue;
                if (ro & 1) { uint64_t ext = ro & ~1ULL; mach_vm_read_overwrite(mach_task_self(), ext, 8, (mach_vm_address_t)&ro, &n); }
            }
            if (mach_vm_read_overwrite(mach_task_self(), ro + 0x18, 8, (mach_vm_address_t)&namep, &n)) continue;
            char name[96] = {0};
            mach_vm_read_overwrite(mach_task_self(), namep, sizeof name - 1, (mach_vm_address_t)name, &n);
            dprintf(fd, "OBJ x%d %llx class %llx %s\n", r, obj, cls, name);
        }
        // Memory behind pointer-like registers and the first stack words.
        uint64_t seen[96];
        int nseen = 0;
        for (int i = 0; i < 29 + 64; i++) {
            uint64_t v = i < 29 ? ss->__x[i] : (i - 29 < (int)(got / 8) ? words[i - 29] : 0);
            if ((v >> 63) && (v & 0x7fffffffffffffffULL) >= 0x100000000ULL && (v & 0x7fffffffffffffffULL) <= 0x2ffffffffULL)
                v &= 0x7fffffffffffffffULL;  // bridge-object style tag bit
            if (v < 0x100000000ULL || v > 0x2ffffffffULL) continue;
            v &= ~7ULL;
            int dup = 0;
            for (int j = 0; j < nseen; j++) if (seen[j] == v) dup = 1;
            if (dup || nseen == 96) continue;
            seen[nseen++] = v;
            uint64_t mem[16];
            mach_vm_size_t n = 0;
            if (mach_vm_read_overwrite(mach_task_self(), v - 16, sizeof mem,
                                       (mach_vm_address_t)mem, &n) != KERN_SUCCESS) continue;
            dprintf(fd, "MEM %llx:", (unsigned long long)v);
            for (unsigned k = 0; k < n / 8; k++) {
                Dl_info di;
                if (mem[k] > 0x100000000ULL && dladdr((void *)(mem[k] & 0x0000000fffffffffULL), &di) && di.dli_fname) {
                    const char *b = strrchr(di.dli_fname, '/');
                    dprintf(fd, " %llx<%s+0x%llx>", (unsigned long long)mem[k], b ? b + 1 : di.dli_fname,
                            (unsigned long long)((mem[k] & 0x0000000fffffffffULL) - (uint64_t)di.dli_fbase));
                } else dprintf(fd, " %llx", (unsigned long long)mem[k]);
            }
            dprintf(fd, "\n");
        }
        close(fd);
    }
    signal(sig, SIG_DFL);
}

typedef struct { const void *value; uintptr_t state; } Response;
typedef Response (*PrespecFn)(uintptr_t, const void *const *, const void *, void *);
static PrespecFn originalPrespec;
static Response hookPrespec(uintptr_t request, const void *const *args, const void *desc, void *token) {
    if (args && !args[0]) {
        int fd = open("/private/var/tmp/prespec.txt", O_WRONLY | O_CREAT | O_APPEND, 0644);
        if (fd >= 0) {
            dprintf(fd, "null arg desc %p token %p slide %lx lr %p\n", desc, token,
                    (unsigned long)_dyld_get_image_vmaddr_slide(0), __builtin_return_address(0));
            close(fd);
        }
    }
    return originalPrespec(request, args, desc, token);
}

typedef Response (*ArrayFn)(uintptr_t, const void *);
static ArrayFn originalArray;
static Response hookArray(uintptr_t request, const void *element) {
    if (!element) {
        int fd = open("/private/var/tmp/prespec.txt", O_WRONLY | O_CREAT | O_APPEND, 0644);
        if (fd >= 0) {
            void **fp = __builtin_frame_address(0);
            dprintf(fd, "Array<NULL> lr %p", __builtin_return_address(0));
            for (int i = 0; i < 8 && fp; i++) { dprintf(fd, " %p", fp[1]); fp = *fp; }
            dprintf(fd, "\n");
            close(fd);
        }
    }
    return originalArray(request, element);
}

typedef const void *(*NameFn)(const char *, size_t, const void *, const void *const *);
static NameFn originalName;
static const void *hookName(const char *name, size_t len, const void *ctx, const void *const *args) {
    const void *r = originalName(name, len, ctx, args);
    if (!r) {
        int fd = open("/private/var/tmp/prespec.txt", O_WRONLY | O_CREAT | O_APPEND, 0644);
        if (fd >= 0) {
            dprintf(fd, "NULL name len %zu:", len);
            for (size_t i = 0; i < len && i < 200; i++) {
                unsigned char c = name[i];
                if (c >= 0x20 && c < 0x7f) dprintf(fd, "%c", c); else dprintf(fd, "\\x%02x", c);
            }
            dprintf(fd, "\n");
            close(fd);
        }
    }
    return r;
}

// Apps that ship their own crash reporter install signal handlers after this
// library loads. Keep re-installing ours so the dump still runs first.
static void *rearm(void *unused) {
    for (int i = 0; i < 1200; i++) {
        struct sigaction cur;
        int signals[] = {SIGSEGV, SIGBUS, SIGABRT, SIGTRAP};
        for (int k = 0; k < 4; k++) {
            sigaction(signals[k], NULL, &cur);
            if (cur.sa_sigaction != dump) {
                struct sigaction sa = {0};
                sa.sa_sigaction = dump; sa.sa_flags = SA_SIGINFO;
                sigaction(signals[k], &sa, NULL);
            }
        }
        usleep(50000);
    }
    return NULL;
}

__attribute__((constructor)) static void install(void) {
    pthread_t t; pthread_create(&t, NULL, rearm, NULL); pthread_detach(t);
    void *ek = dlopen("/usr/lib/libellekit.dylib", RTLD_NOW);
    void (*hook)(void *, void *, void **) = ek ? dlsym(ek, "MSHookFunction") : NULL;
    void *target = dlsym(RTLD_DEFAULT, "swift_getCanonicalPrespecializedGenericMetadata");
    if (hook && target) hook(target, (void *)hookPrespec, (void **)&originalPrespec);
    void *core = dlopen("/usr/lib/swift/libswiftCore.dylib", RTLD_NOLOAD | RTLD_LAZY);
    void *byName = core ? dlsym(core, "swift_getTypeByMangledNameInContext") : NULL;
    if (hook && byName) hook(byName, (void *)hookName, (void **)&originalName);
    void *array = dlsym(RTLD_DEFAULT, "$sSaMa");
    if (hook && array) hook(array, (void *)hookArray, (void **)&originalArray);
    struct sigaction sa = {0};
    sa.sa_sigaction = dump;
    sa.sa_flags = SA_SIGINFO;
    sigaction(SIGSEGV, &sa, NULL);
    sigaction(SIGBUS, &sa, NULL);
    sigaction(SIGABRT, &sa, NULL);
    sigaction(SIGTRAP, &sa, NULL);
}
