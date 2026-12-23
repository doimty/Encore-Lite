// Diagnostic only: exercises the system services a UI app depends on and reports what each returns.
// Run once normally (iOS 16 frameworks) and once inside a chroot of the iOS 27 root (iOS 27 frameworks
// talking to the running iOS 16 daemons) to see which client/daemon protocols are compatible.
// Every framework is reached through dlopen/dlsym so the same binary runs in both worlds.
//   worldprobe [prefs] [ls] [rbs] [fonts] [screen] [ca]
#include <dlfcn.h>
#include <execinfo.h>
#include <mach-o/dyld.h>
#include <mach-o/getsect.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

typedef const void *id;
typedef const void *SEL;
static void *msgfn;
#define MSG0(o, s) ((id (*)(id, SEL))msgfn)((o), selname(s))
#define MSG1(o, s, a) ((id (*)(id, SEL, id))msgfn)((o), selname(s), (a))
#define MSG2(o, s, a, b) ((id (*)(id, SEL, id, id))msgfn)((o), selname(s), (a), (b))
#define MSG3B(o, s, a, b, c) ((id (*)(id, SEL, id, signed char, void *))msgfn)((o), selname(s), (a), (b), (c))
static SEL (*selname)(const char *);
static id (*getclass)(const char *);
static const char *(*cfstr_cstr)(id, int);
static id (*cfstr_make)(id, const char *, int);
static id (*cfdesc)(id);
static long (*cfcount)(id);

static void *lib(const char *path) {
    void *h = dlopen(path, RTLD_NOW | RTLD_GLOBAL);
    if (!h) printf("  dlopen %s: %s\n", path, dlerror());
    return h;
}
static id S(const char *s) { return cfstr_make(NULL, s, 0x08000100); }
static const char *D(id obj) {
    static char buf[600];
    if (!obj) return "(nil)";
    id d = cfdesc(obj);
    const char *c = d ? cfstr_cstr(d, 0x08000100) : NULL;
    snprintf(buf, sizeof buf, "%s", c ? c : "?");
    for (char *p = buf; *p; p++) if (*p == '\n') *p = ' ';
    return buf;
}
static id M(id obj, const char *sel) { return obj ? MSG0(obj, sel) : NULL; }
static id C(const char *name) { id c = getclass(name); if (!c) printf("  class %s missing\n", name); return c; }
static int want(int argc, char **argv, const char *what) {
    if (argc < 2) return 1;
    for (int i = 1; i < argc; i++) if (!strcmp(argv[i], what)) return 1;
    return 0;
}

// On abort, print every image's crash annotation (the abort reason libraries record) and a backtrace.
struct crash_info { uint64_t version; const char *message; const char *signature; const char *backtrace; const char *message2; };
static void onAbort(int sig) {
    char line[1200];
    int n = snprintf(line, sizeof line, "\n!! signal %d\n", sig); write(1, line, n);
    for (uint32_t i = 0; i < _dyld_image_count(); i++) {
        unsigned long size = 0;
        const struct crash_info *ci = (const void *)getsectiondata((const void *)_dyld_get_image_header(i), "__DATA", "__crash_info", &size);
        if (!ci || size < sizeof *ci) continue;
        if (ci->message) { n = snprintf(line, sizeof line, "!! %s: %.900s\n", strrchr(_dyld_get_image_name(i), '/') + 1, ci->message); write(1, line, n); }
        if (ci->message2) { n = snprintf(line, sizeof line, "!! %s (2): %.900s\n", strrchr(_dyld_get_image_name(i), '/') + 1, ci->message2); write(1, line, n); }
    }
    void *frames[40];
    int count = backtrace(frames, 40);
    for (int i = 0; i < count; i++) {
        Dl_info info;
        if (dladdr(frames[i], &info) && info.dli_fname) {
            n = snprintf(line, sizeof line, "!!   %s+0x%lx %s\n", strrchr(info.dli_fname, '/') + 1,
                         (unsigned long)((char *)frames[i] - (char *)info.dli_fbase), info.dli_sname ? info.dli_sname : "");
            write(1, line, n);
        }
    }
    signal(sig, SIG_DFL);
    raise(sig);
}

int main(int argc, char **argv) {
    setvbuf(stdout, NULL, _IONBF, 0);
    signal(SIGABRT, onAbort); signal(SIGSEGV, onAbort); signal(SIGBUS, onAbort); signal(SIGTRAP, onAbort); signal(SIGILL, onAbort);
    void *objc = lib("/usr/lib/libobjc.A.dylib");
    void *cf = lib("/System/Library/Frameworks/CoreFoundation.framework/CoreFoundation");
    if (!objc || !cf) return 2;
    msgfn = dlsym(objc, "objc_msgSend"); selname = dlsym(objc, "sel_registerName"); getclass = dlsym(objc, "objc_getClass");
    cfstr_cstr = dlsym(cf, "CFStringGetCStringPtr"); cfstr_make = dlsym(cf, "CFStringCreateWithCString");
    cfdesc = dlsym(cf, "CFCopyDescription"); cfcount = dlsym(cf, "CFArrayGetCount");
    id version = ((id (*)(void))dlsym(cf, "CFCopySystemVersionDictionary") ?: (id (*)(void))0) ? ((id (*)(void))dlsym(cf, "_CFCopySystemVersionDictionary"))() : NULL;
    printf("world: CoreFoundation version %.1f\n", *(double *)dlsym(cf, "kCFCoreFoundationVersionNumber"));
    (void)version;
    lib("/System/Library/Frameworks/Foundation.framework/Foundation");

    if (want(argc, argv, "prefs")) {
        printf("[prefs] cfprefsd\n");
        id (*copy)(id, id) = dlsym(cf, "CFPreferencesCopyAppValue");
        id anyApp = *(id *)dlsym(cf, "kCFPreferencesAnyApplication");
        printf("  AppleLanguages = %s\n", D(copy(S("AppleLanguages"), anyApp)));
        printf("  AppleLocale = %s\n", D(copy(S("AppleLocale"), anyApp)));
        id defaults = MSG0(C("NSUserDefaults"), "alloc");
        defaults = MSG1(defaults, "initWithSuiteName:", S("com.encore.worldprobe"));
        MSG2(defaults, "setObject:forKey:", S("written-by-probe"), S("probeKey"));
        M(defaults, "synchronize");
        printf("  write+read back = %s\n", D(MSG1(defaults, "objectForKey:", S("probeKey"))));
        MSG1(defaults, "removeObjectForKey:", S("probeKey"));
        M(defaults, "synchronize");
    }
    if (argc > 1 && (want(argc, argv, "prefswrite") || want(argc, argv, "prefsread"))) {
        id (*set)(id, id, id) = dlsym(cf, "CFPreferencesSetAppValue");
        id (*copy)(id, id) = dlsym(cf, "CFPreferencesCopyAppValue");
        char (*sync)(id) = dlsym(cf, "CFPreferencesAppSynchronize");
        if (want(argc, argv, "prefswrite")) { set(S("crossWorldKey"), S("set-in-this-world"), S("com.encore.worldprobe")); sync(S("com.encore.worldprobe")); }
        if (want(argc, argv, "prefsclear")) { set(S("crossWorldKey"), NULL, S("com.encore.worldprobe")); sync(S("com.encore.worldprobe")); }
        printf("[prefs] crossWorldKey = %s\n", D(copy(S("crossWorldKey"), S("com.encore.worldprobe"))));
    }
    if (want(argc, argv, "ls")) {
        printf("[ls] LaunchServices / lsd\n");
        lib("/System/Library/Frameworks/MobileCoreServices.framework/MobileCoreServices");
        id ws = M(C("LSApplicationWorkspace"), "defaultWorkspace");
        id apps = M(ws, "allInstalledApplications");
        printf("  installed applications: %ld\n", apps ? cfcount(apps) : -1L);
        id proxy = MSG1(C("LSApplicationProxy"), "applicationProxyForIdentifier:", S("com.apple.mobilesafari"));
        printf("  Safari proxy: %s\n", D(M(proxy, "localizedName")));
        id rec = MSG0(C("LSApplicationRecord"), "alloc");
        void *err = NULL;
        rec = rec ? MSG3B(rec, "initWithBundleIdentifier:allowPlaceholder:error:", S("com.duolingo.DuolingoMobile"), 0, &err) : NULL;
        printf("  Duolingo record: %s\n", D(M(rec, "localizedName")));
    }
    if (want(argc, argv, "rbs")) {
        printf("[rbs] RunningBoard\n");
        lib("/System/Library/PrivateFrameworks/RunningBoardServices.framework/RunningBoardServices");
        id handle = M(C("RBSProcessHandle"), "currentProcess");
        printf("  current process handle: %s\n", D(handle));
        printf("  state: %s\n", D(M(handle, "currentState")));
    }
    if (want(argc, argv, "fonts")) {
        printf("[fonts] CoreText\n");
        void *ct = lib("/System/Library/Frameworks/CoreText.framework/CoreText");
        id (*mk)(id, double, void *) = ct ? dlsym(ct, "CTFontCreateWithName") : NULL;
        id (*nm)(id) = ct ? dlsym(ct, "CTFontCopyFullName") : NULL;
        if (mk && nm) printf("  .SFUI-Regular -> %s\n", D(nm(mk(S(".SFUI-Regular"), 17, NULL))));
        if (mk && nm) printf("  Helvetica -> %s\n", D(nm(mk(S("Helvetica"), 17, NULL))));
    }
    if (want(argc, argv, "screen")) {
        printf("[screen] UIKit / backboardd display services\n");
        lib("/System/Library/Frameworks/UIKit.framework/UIKit");
        id screen = M(C("UIScreen"), "mainScreen");
        printf("  main screen: %s\n", D(screen));
        printf("  traits: %s\n", D(M(screen, "traitCollection")));
    }
    if (argc > 1 && want(argc, argv, "ca")) {   // only when asked: talks to backboardd's render server
        printf("[ca] CoreAnimation render server\n");
        lib("/System/Library/Frameworks/QuartzCore.framework/QuartzCore");
        id ctx = MSG1(C("CAContext"), "remoteContextWithOptions:", MSG0(C("NSDictionary"), "dictionary"));
        printf("  remote context: %s\n", D(ctx));
        printf("  context id: %u\n", ctx ? (unsigned)(uintptr_t)M(ctx, "contextId") : 0);
        id layer = M(C("CALayer"), "layer");
        if (ctx && layer) {
            MSG1(ctx, "setLayer:", layer);
            M(C("CATransaction"), "flush");
            printf("  committed a layer tree\n");
        }
    }
    printf("done\n");
    return 0;
}
