// Diagnostic tweak (not installed by any build): shows why MTLCompilerService refuses a Metal library.
//
// The compiler service hides its LLVM errors (the system log shows "LLVM ERROR: <private>" and the abort reason is only a SHA-256 of
// the message), and a bitcode problem reaches the client as just "Compiler encountered an internal error". Inside the service this
// dylib hooks abort_with_reason()/abort() and syslog()s the message-like strings reachable from the stack (the LLVM error text is a
// std::string in the caller's frame), and mirrors everything the service writes to stderr. Read it with `idevicesyslog | grep ENCML-DIAG`.
//
// Install (temporary): build like diagnostics/*.c (see memory/encore-workflow-gotchas: clang -target arm64-apple-ios16.0 ... then
// `xcrun ld -dylib`, ldid -S), then
//   /usr/lib/TweakInject/encml_diag.dylib   and   /usr/lib/TweakInject/encml_diag.plist with
//   <dict><key>Filter</key><dict><key>Executables</key><array><string>MTLCompilerService</string></array></dict></dict>
// Remove both files when done (the service is respawned per request, nothing to restart).
// Diagnostic tweak (temporary): inside MTLCompilerService, when the process aborts, dump message-like strings reachable
// from the stack (the LLVM error text is a std::string in the caller's frame) through syslog().
#include <dlfcn.h>
#include <stdint.h>
#include <string.h>
#include <stdio.h>
#include <ctype.h>
#include <syslog.h>
#include <mach/mach.h>
#include <mach/mach_vm.h>

static int readable(uint64_t addr, void *buf, size_t n) {
    mach_vm_size_t out = 0;
    return mach_vm_read_overwrite(mach_task_self(), addr, n, (mach_vm_address_t)buf, &out) == KERN_SUCCESS && out == n;
}
static int interesting(const char *s) {
    static const char *const keys[] = {"nvalid", "nknown", "onflict", "xpected", "rror", "itcode", "ecord", "ttribute", "ndefined", "alformed", "ersion", "ncompatible"};
    for (unsigned i = 0; i < sizeof keys / sizeof *keys; i++) if (strstr(s, keys[i])) return 1;
    return 0;
}
static void dump_strings(void) {
    uint64_t sp = (uint64_t)__builtin_frame_address(0);
    char seen[8][160]; int nseen = 0;
    for (uint64_t a = sp; a < sp + 0x6000; a += 8) {
        uint64_t w; if (!readable(a, &w, 8)) break;
        char buf[160];
        // string stored inline (short std::string) or pointed to by a word
        const uint64_t cands[2] = {a, w};
        for (int k = 0; k < 2; k++) {
            if (k == 1 && (w < 0x100000000ull || w > 0x7fffffffffull)) continue;
            if (!readable(cands[k], buf, 120)) continue;
            buf[120] = 0;
            size_t n = 0; while (n < 120 && buf[n] >= 0x20 && buf[n] < 0x7f) n++;
            if (n < 8) continue;
            buf[n] = 0;
            if (!interesting(buf)) continue;
            int dup = 0; for (int i = 0; i < nseen; i++) if (!strcmp(seen[i], buf)) dup = 1;
            if (dup || nseen >= 8) continue;
            strncpy(seen[nseen++], buf, 159);
            syslog(LOG_ERR, "ENCML-DIAG str(%d): %s", k, buf);
        }
    }
}
static void (*orig_abort)(uint32_t, uint64_t, const char *, uint64_t);
static void hook_abort(uint32_t ns, uint64_t code, const char *reason, uint64_t flags) {
    syslog(LOG_ERR, "ENCML-DIAG abort_with_reason reason=%.200s", reason ? reason : "(null)");
    dump_strings();
    orig_abort(ns, code, reason, flags);
}
#include <unistd.h>
static ssize_t (*orig_write)(int, const void *, size_t);
static ssize_t hook_write(int fd, const void *buf, size_t n) {
    if (fd == 2 && n > 0) {
        char tmp[600]; size_t m = n < sizeof tmp - 1 ? n : sizeof tmp - 1;
        memcpy(tmp, buf, m); tmp[m] = 0;
        syslog(LOG_ERR, "ENCML-DIAG stderr: %s", tmp);
    }
    return orig_write(fd, buf, n);
}
static void (*orig_abort0)(void);
static void hook_abort0(void) {
    syslog(LOG_ERR, "ENCML-DIAG abort()");
    dump_strings();
    orig_abort0();
}
__attribute__((constructor)) static void init(void) {
    void *ek = dlopen("/usr/lib/libellekit.dylib", RTLD_LAZY);
    void (*hook)(void *, void *, void **) = ek ? (void (*)(void *, void *, void **))dlsym(ek, "MSHookFunction") : NULL;
    void *a = dlsym(RTLD_DEFAULT, "abort_with_reason");
    if (hook && a) hook(a, (void *)hook_abort, (void **)&orig_abort);
    void *w = dlsym(RTLD_DEFAULT, "write");
    if (hook && w) hook(w, (void *)hook_write, (void **)&orig_write);
    void *b = dlsym(RTLD_DEFAULT, "abort");
    if (hook && b) hook(b, (void *)hook_abort0, (void **)&orig_abort0);
}
