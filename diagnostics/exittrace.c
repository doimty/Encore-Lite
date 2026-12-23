// Diagnostic only: records who ends the process. Load with
// `rewrite_installed.py --extra-dylib /usr/lib/encore-exittrace.dylib`; output goes to
// /private/var/tmp/exittrace.txt. Useful when an app quits silently (no crash report), which
// is what an app does when it decides the device is jailbroken or tampered with.
#include <dlfcn.h>
#include <fcntl.h>
#include <mach-o/dyld.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

static void trace(const char *what) {
    int fd = open("/private/var/tmp/exittrace.txt", O_WRONLY | O_CREAT | O_APPEND, 0644);
    if (fd < 0) return;
    dprintf(fd, "[%d] %s\n", getpid(), what);
    void **fp = __builtin_frame_address(0);
    for (int i = 0; i < 24 && fp; i++) {
        void *pc = fp[1];
        Dl_info di;
        if (pc && dladdr(pc, &di) && di.dli_fname) {
            const char *b = strrchr(di.dli_fname, '/');
            dprintf(fd, "  %s+0x%lx %s\n", b ? b + 1 : di.dli_fname, (unsigned long)((char *)pc - (char *)di.dli_fbase),
                    di.dli_sname ? di.dli_sname : "");
        }
        void **next = fp[0];
        if (next <= fp) break;
        fp = next;
    }
    close(fd);
}

static void (*realExit)(int);
static void (*real_Exit)(int);
static void (*realAbort)(void);
static int (*realKill)(pid_t, int);

static void hookExit(int code) { trace("exit"); realExit(code); }
static void hook_Exit(int code) { trace("_exit"); real_Exit(code); }
static void hookAbort(void) { trace("abort"); realAbort(); }

static int (*realPthreadKill)(pthread_t, int);
static int hookPthreadKill(pthread_t t, int sig) { if (sig == SIGKILL || sig == SIGABRT || sig == SIGTERM) trace("pthread_kill"); return realPthreadKill(t, sig); }
static int (*realRaise)(int);
static int hookRaise(int sig) { trace("raise"); return realRaise(sig); }
static int (*realKillpg)(pid_t, int);
static int hookKillpg(pid_t pg, int sig) { trace("killpg"); return realKillpg(pg, sig); }
static void (*realPayload)(unsigned, unsigned, void *, size_t, const char *, uint64_t);
static void hookPayload(unsigned ns, unsigned code, void *p, size_t n, const char *r, uint64_t f) { trace("abort_with_payload"); realPayload(ns, code, p, n, r, f); }

static int (*realTaskTerminate)(unsigned);
static int hookTaskTerminate(unsigned t) { trace("task_terminate"); return realTaskTerminate(t); }
static int (*realSyscall)(int, ...);
static int hookSyscall(int n, long a, long b, long c) { char buf[64]; snprintf(buf, sizeof buf, "syscall(%d)", n); trace(buf); return realSyscall(n, a, b, c); }
static int (*realPosixSpawn)(pid_t *, const char *, const void *, const void *, char *const[], char *const[]);
static int hookPosixSpawn(pid_t *p, const char *path, const void *fa, const void *at, char *const argv[], char *const envp[]) { trace(path ? path : "posix_spawn"); return realPosixSpawn(p, path, fa, at, argv, envp); }
static int hookKill(pid_t pid, int sig) { if (pid == getpid() || pid == 0) trace("kill(self)"); return realKill(pid, sig); }

__attribute__((constructor))
static void install(void) {
    void *ek = dlopen("/usr/lib/libellekit.dylib", RTLD_LAZY);
    void (*hook)(void *, void *, void **) = ek ? (void (*)(void *, void *, void **))dlsym(ek, "MSHookFunction") : NULL;
    trace("loaded");
    if (!hook) { trace("no ElleKit"); return; }
    hook(dlsym(RTLD_DEFAULT, "exit"), hookExit, (void **)&realExit);
    hook(dlsym(RTLD_DEFAULT, "_exit"), hook_Exit, (void **)&real_Exit);
    hook(dlsym(RTLD_DEFAULT, "abort"), hookAbort, (void **)&realAbort);
    hook(dlsym(RTLD_DEFAULT, "kill"), hookKill, (void **)&realKill);
    hook(dlsym(RTLD_DEFAULT, "pthread_kill"), hookPthreadKill, (void **)&realPthreadKill);
    hook(dlsym(RTLD_DEFAULT, "task_terminate"), hookTaskTerminate, (void **)&realTaskTerminate);
    hook(dlsym(RTLD_DEFAULT, "syscall"), hookSyscall, (void **)&realSyscall);
    hook(dlsym(RTLD_DEFAULT, "posix_spawn"), hookPosixSpawn, (void **)&realPosixSpawn);
    hook(dlsym(RTLD_DEFAULT, "raise"), hookRaise, (void **)&realRaise);
    hook(dlsym(RTLD_DEFAULT, "killpg"), hookKillpg, (void **)&realKillpg);
    hook(dlsym(RTLD_DEFAULT, "abort_with_payload"), hookPayload, (void **)&realPayload);
}
