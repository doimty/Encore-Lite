// Keep rewritten apps from seeing the jailbreak they run on.
//
// Banking, ride-hailing and many other apps probe for Cydia, MobileSubstrate, sshd and friends
// and quietly quit when they find them. Nothing about running an app unmodified on this phone
// requires those files to be visible to it, so the app's view of the filesystem, its URL-scheme
// probes and its list of loaded images omit them.
//
// What is hidden is a fixed list of jailbreak artifacts (paths, URL schemes, image names), never
// anything of the app's own. Only the process's file-probing entry points are filtered; dyld and
// the injected libraries keep their real view. With /private/var/tmp/encore-show-jailbreak
// present nothing is hidden (for diagnosing).
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <dirent.h>
#import <dlfcn.h>
#import <errno.h>
#import <fcntl.h>
#import <mach-o/dyld.h>
#import <objc/runtime.h>
#import <os/lock.h>
#import <stdlib.h>
#import <stdarg.h>
#import <stdio.h>
#import <string.h>
#import <sys/stat.h>
#import <unistd.h>
#import "../common/ElleKit.h"

static const char *const kHiddenPrefixes[] = {
    "/Applications/Cydia.app", "/Applications/Sileo.app", "/Applications/Zebra.app", "/Applications/Installer.app",
    "/Applications/Filza.app", "/Applications/blackra1n.app", "/Applications/FakeCarrier.app",
    "/Applications/Icy.app", "/Applications/IntelliScreen.app", "/Applications/MxTube.app",
    "/Applications/RockApp.app", "/Applications/SBSettings.app", "/Applications/WinterBoard.app",
    "/Library/MobileSubstrate", "/Library/PreferenceBundles", "/Library/PreferenceLoader",
    "/Library/Frameworks/CydiaSubstrate", "/Library/TweakInject", "/Library/dpkg",
    "/usr/lib/libsubstrate*", "/usr/lib/substrate*", "/usr/lib/TweakInject*", "/usr/lib/libhooker*",
    "/usr/lib/libellekit*", "/usr/lib/libjailbreak*", "/usr/lib/libroot*", "/usr/lib/EncoreApps16*", "/usr/lib/EncoreModern16*",
    "/usr/lib/encorecompat*", "/usr/lib/encore-*", "/usr/lib/libcycript*", "/usr/lib/pspawn_payload*",
    "/usr/sbin/sshd", "/usr/bin/sshd", "/usr/bin/ssh", "/usr/libexec/sftp-server", "/usr/libexec/ssh-keysign",
    "/usr/libexec/cydia", "/usr/bin/cycript", "/usr/local/bin/cycript", "/usr/bin/apt", "/usr/bin/dpkg",
    "/usr/bin/ldid", "/usr/bin/frida", "/usr/sbin/frida-server", "/usr/local/bin/frida",
    "/bin/bash", "/bin/sh", "/bin/zsh", "/bin/su", "/usr/bin/su", "/usr/bin/sudo",
    "/etc/apt", "/etc/ssh", "/etc/clutch", "/var/lib/apt", "/var/lib/cydia", "/var/lib/dpkg", "/var/cache/apt",
    "/var/log/syslog", "/var/tmp/cydia.log", "/var/stash", "/var/jb", "/var/binpack", "/var/mobile/Library/Cydia",
    "/var/mobile/Library/Sileo", "/var/mobile/Library/Preferences/ABPattern",
    "/private/var/lib/apt", "/private/var/lib/cydia", "/private/var/lib/dpkg", "/private/var/stash",
    "/private/var/tmp/cydia.log", "/private/var/mobile/Library/SBSettings", "/private/var/binpack",
    "/private/etc/apt", "/private/etc/ssh", "/private/jailbreak.txt", "/cores/binpack",
    "/System/Library/LaunchDaemons/com.saurik*", "/System/Library/LaunchDaemons/com.ikey*",
    "/System/Library/LaunchDaemons/com.openssh*", "/System/Library/LaunchDaemons/com.bigboss*",
    "/.bootstrapped", "/.installed_unc0ver", "/.cydia_no_stash", "/jb", "/odyssey", "/taurine", "/chimera",
    "/electra", "/procursus", "/rootfs", "/basebin", "/usr/share/jailbreak", "/usr/lib/libjb*",
};

static const char *const kHiddenImageSubstrings[] = {
    "EncoreApps16", "EncoreModern16", "encorecompat", "encore-", "libellekit", "ellekit", "substrate", "Substrate", "TweakInject",
    "libhooker", "systemhook", "libroot", "libjailbreak", "Frida", "frida", "cycript", "SSLKillSwitch", "/cores/binpack",
    "libswift_errno", "libswift_stdio", "libswift_signal", "/var/jb/", "/procursus/",      // the last two: rootless
};

static const char *const kHiddenSchemes[] = {"cydia", "sileo", "zbra", "installer", "filza", "activator", "undecimus"};

static BOOL gShow;

static BOOL hiddenPath(const char *path) {
    if (gShow || !path || !*path) return NO;
    // Resolve the common spellings of the same path.
    if (!strncmp(path, "/private/var/", 13)) path += 8;
    else if (!strncmp(path, "/private/etc/", 13)) path += 8;
    for (size_t i = 0; i < sizeof kHiddenPrefixes / sizeof *kHiddenPrefixes; i++) {
        const char *entry = kHiddenPrefixes[i];
        size_t n = strlen(entry);
        BOOL namePrefix = entry[n - 1] == '*';   // matches any name that starts this way
        if (namePrefix) { if (!strncmp(path, entry, n - 1)) return YES; continue; }
        if (!strncmp(path, entry, n) && (path[n] == 0 || path[n] == '/')) return YES;
    }
    return NO;
}

static int (*real_stat)(const char *, struct stat *);
static int hook_stat(const char *path, struct stat *buf) {
    if (hiddenPath(path)) { errno = ENOENT; return -1; }
    return real_stat(path, buf);
}
static int (*real_lstat)(const char *, struct stat *);
static int hook_lstat(const char *path, struct stat *buf) {
    if (hiddenPath(path)) { errno = ENOENT; return -1; }
    return real_lstat(path, buf);
}
static int (*real_access)(const char *, int);
static int hook_access(const char *path, int mode) {
    if (hiddenPath(path)) { errno = ENOENT; return -1; }
    return real_access(path, mode);
}
static int (*real_faccessat)(int, const char *, int, int);
static int hook_faccessat(int fd, const char *path, int mode, int flag) {
    if (path && path[0] == '/' && hiddenPath(path)) { errno = ENOENT; return -1; }
    return real_faccessat(fd, path, mode, flag);
}
static FILE *(*real_fopen)(const char *, const char *);
static FILE *hook_fopen(const char *path, const char *mode) {
    if (hiddenPath(path)) { errno = ENOENT; return NULL; }
    return real_fopen(path, mode);
}
static DIR *(*real_opendir)(const char *);
static DIR *hook_opendir(const char *path) {
    if (hiddenPath(path)) { errno = ENOENT; return NULL; }
    return real_opendir(path);
}
static char *(*real_getenv)(const char *);
static char *hook_getenv(const char *name) {
    if (!gShow && name && (!strncmp(name, "DYLD_", 5) || !strcmp(name, "_MSSafeMode") || !strcmp(name, "_SafeMode"))) return NULL;
    return real_getenv(name);
}

// The images an app can enumerate. dyld's own list is untouched; these entry points map a visible
// index onto the real one.
static uint32_t (*real_imageCount)(void);
static const char *(*real_imageName)(uint32_t);
static const struct mach_header *(*real_imageHeader)(uint32_t);
static intptr_t (*real_imageSlide)(uint32_t);

static BOOL hiddenImageName(const char *name) {
    if (gShow || !name) return NO;
    for (size_t i = 0; i < sizeof kHiddenImageSubstrings / sizeof *kHiddenImageSubstrings; i++)
        if (strstr(name, kHiddenImageSubstrings[i])) return YES;
    return NO;
}
// Apps with tamper detection walk the image list over and over, so the visible-to-real index map is
// built once per change of the real image count rather than on every call.
static uint32_t *gVisibleMap;
static uint32_t gVisibleCount, gMappedTotal = UINT32_MAX;
static os_unfair_lock gMapLock = OS_UNFAIR_LOCK_INIT;

static void refreshMapLocked(void) {
    uint32_t total = real_imageCount();
    if (total == gMappedTotal && gVisibleMap) return;
    uint32_t *map = malloc((total ? total : 1) * sizeof *map);
    uint32_t visible = 0;
    for (uint32_t i = 0; i < total; i++)
        if (!hiddenImageName(real_imageName(i))) map[visible++] = i;
    free(gVisibleMap);
    gVisibleMap = map;
    gVisibleCount = visible;
    gMappedTotal = total;
}
static uint32_t realIndex(uint32_t visible) {
    os_unfair_lock_lock(&gMapLock);
    refreshMapLocked();
    uint32_t result = visible < gVisibleCount ? gVisibleMap[visible] : UINT32_MAX;
    os_unfair_lock_unlock(&gMapLock);
    return result;
}
static uint32_t hook_imageCount(void) {
    os_unfair_lock_lock(&gMapLock);
    refreshMapLocked();
    uint32_t visible = gVisibleCount;
    os_unfair_lock_unlock(&gMapLock);
    return visible;
}
static const char *hook_imageName(uint32_t i) { uint32_t r = realIndex(i); return r == UINT32_MAX ? NULL : real_imageName(r); }
static const struct mach_header *hook_imageHeader(uint32_t i) { uint32_t r = realIndex(i); return r == UINT32_MAX ? NULL : real_imageHeader(r); }
static intptr_t hook_imageSlide(uint32_t i) { uint32_t r = realIndex(i); return r == UINT32_MAX ? 0 : real_imageSlide(r); }

// Objective-C probes.
static BOOL (*origExists)(id, SEL, NSString *);
static BOOL swizzledExists(id self, SEL sel, NSString *path) {
    if (hiddenPath(path.length ? path.UTF8String : NULL)) return NO;
    return origExists(self, sel, path);
}
static BOOL (*origExistsDir)(id, SEL, NSString *, BOOL *);
static BOOL swizzledExistsDir(id self, SEL sel, NSString *path, BOOL *dir) {
    if (hiddenPath(path.length ? path.UTF8String : NULL)) return NO;
    return origExistsDir(self, sel, path, dir);
}
static BOOL (*origCanOpen)(id, SEL, NSURL *);
static BOOL swizzledCanOpen(id self, SEL sel, NSURL *url) {
    if (!gShow && url.scheme) {
        for (size_t i = 0; i < sizeof kHiddenSchemes / sizeof *kHiddenSchemes; i++)
            if ([url.scheme caseInsensitiveCompare:@(kHiddenSchemes[i])] == NSOrderedSame) return NO;
    }
    return origCanOpen(self, sel, url);
}

static void swizzle(Class cls, SEL sel, IMP replacement, IMP *original) {
    Method m = class_getInstanceMethod(cls, sel);
    if (!m) return;
    *original = method_setImplementation(m, replacement);
}

static void hookC(void (*hook)(void *, void *, void **), const char *name, void *replacement, void **original) {
    void *target = dlsym(RTLD_DEFAULT, name);
    if (target) hook(target, replacement, original);
}

__attribute__((constructor))
static void installJailbreakHiding(void) {
    // Apps listed in shims/modern/show-jailbreak.txt see the phone as it is: for a bank, an authenticator or protected
    // video, hiding it would defeat a security check. If such an app then refuses to run, that is its answer.
    // The list is next to this library: in /usr/lib, or in the app itself when the jailbreak is rootless.
    Dl_info own;
    NSString *folder = dladdr((void *)installJailbreakHiding, &own) && own.dli_fname ? @(own.dli_fname).stringByDeletingLastPathComponent : @"/usr/lib";
    folder = [folder stringByAppendingString:@"/encore27/show-jailbreak/"];
    NSString *identifier = NSBundle.mainBundle.bundleIdentifier;
    for (NSString *part = identifier; part.length; ) {      // extensions: com.app.widget is covered by com.app
        if (access([folder stringByAppendingString:part].fileSystemRepresentation, F_OK) == 0) return;
        NSRange dot = [part rangeOfString:@"." options:NSBackwardsSearch];
        part = dot.location == NSNotFound ? nil : [part substringToIndex:dot.location];
    }
    gShow = access("/private/var/tmp/encore-show-jailbreak", F_OK) == 0;
    // Only apps that ship their own code get this (the compat library is loaded only into
    // rewritten apps, but extensions and helpers use it too and gain nothing from hiding).
    swizzle(NSClassFromString(@"NSFileManager"), @selector(fileExistsAtPath:), (IMP)swizzledExists, (IMP *)&origExists);
    swizzle(NSClassFromString(@"NSFileManager"), @selector(fileExistsAtPath:isDirectory:), (IMP)swizzledExistsDir, (IMP *)&origExistsDir);
    swizzle(UIApplication.class, @selector(canOpenURL:), (IMP)swizzledCanOpen, (IMP *)&origCanOpen);

    EncoreHookFunction hook = encoreHookFunction();
    if (!hook) return;
    hookC(hook, "stat", hook_stat, (void **)&real_stat);
    hookC(hook, "lstat", hook_lstat, (void **)&real_lstat);
    hookC(hook, "access", hook_access, (void **)&real_access);
    hookC(hook, "faccessat", hook_faccessat, (void **)&real_faccessat);
    hookC(hook, "fopen", hook_fopen, (void **)&real_fopen);
    hookC(hook, "getenv", hook_getenv, (void **)&real_getenv);
    hookC(hook, "_dyld_image_count", hook_imageCount, (void **)&real_imageCount);
    hookC(hook, "_dyld_get_image_name", hook_imageName, (void **)&real_imageName);
    hookC(hook, "_dyld_get_image_header", hook_imageHeader, (void **)&real_imageHeader);
    hookC(hook, "_dyld_get_image_vmaddr_slide", hook_imageSlide, (void **)&real_imageSlide);
}
