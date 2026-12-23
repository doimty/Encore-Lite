// encore-widget-memory: hold a higher memory limit on third-party WidgetKit extensions.
//
// iOS stops a widget extension at 30 MB. A rewritten widget on iOS 16 carries the compatibility libraries and
// eagerly bound frameworks, and needs more than the same widget does on the OS it was built for (measured on
// 21 December: ChatGPT 76 MB, SoundCloud 42 MB, Brave 33 MB). RunningBoard reapplies its own limit, so the
// process cannot raise it for itself; this root daemon sets it again while such a process runs.
//
// It sleeps until launchd spawns something, then watches only widget extensions under app containers.
#include <CoreFoundation/CoreFoundation.h>
#include <stdbool.h>
#include <stdint.h>
#include <string.h>
#include <sys/event.h>
#include <time.h>
#include <unistd.h>

extern int memorystatus_control(uint32_t command, int32_t pid, uint32_t flags, void *buffer, size_t buffersize);
extern int proc_listallpids(void *buffer, int buffersize);
extern int proc_pidpath(int pid, void *buffer, uint32_t buffersize);

enum { SET_TASK_LIMIT = 6, LIMIT_MB = 100, MAX_PIDS = 4096, STARTUP_SECONDS = 15 };

static bool is_widget_extension(const char *path) {
    const char *end = strstr(path, ".appex/");
    if (!end || !strstr(path, "/containers/Bundle/Application/")) return false;
    char plist[1200];
    size_t length = (size_t)(end - path) + strlen(".appex/");
    if (length + sizeof "Info.plist" > sizeof plist) return false;
    memcpy(plist, path, length);
    strcpy(plist + length, "Info.plist");
    CFURLRef url = CFURLCreateFromFileSystemRepresentation(NULL, (const UInt8 *)plist, (CFIndex)strlen(plist), false);
    CFReadStreamRef stream = url ? CFReadStreamCreateWithFile(NULL, url) : NULL;
    bool widget = false;
    if (stream && CFReadStreamOpen(stream)) {
        CFPropertyListRef info = CFPropertyListCreateWithStream(NULL, stream, 0, kCFPropertyListImmutable, NULL, NULL);
        if (info && CFGetTypeID(info) == CFDictionaryGetTypeID()) {
            CFDictionaryRef extension = CFDictionaryGetValue(info, CFSTR("NSExtension"));
            CFTypeRef point = extension && CFGetTypeID(extension) == CFDictionaryGetTypeID()
                ? CFDictionaryGetValue(extension, CFSTR("NSExtensionPointIdentifier")) : NULL;
            widget = point && CFEqual(point, CFSTR("com.apple.widgetkit-extension"));
        }
        if (info) CFRelease(info);
        CFReadStreamClose(stream);
    }
    if (stream) CFRelease(stream);
    if (url) CFRelease(url);
    return widget;
}

static int pids[MAX_PIDS], known[MAX_PIDS], widgets[MAX_PIDS];
static time_t seen_at[MAX_PIDS];     // when each widget was first seen
static int known_count, widget_count;

static time_t now(void) {
    struct timespec t;
    clock_gettime(CLOCK_MONOTONIC, &t);
    return t.tv_sec;
}

static bool contains(const int *list, int count, int pid) {
    for (int i = 0; i < count; i++)
        if (list[i] == pid) return true;
    return false;
}

// Look at processes that appeared since the last scan, and drop widgets that have exited.
static void scan(void) {
    int n = proc_listallpids(pids, sizeof pids);
    if (n <= 0) return;
    if (n > MAX_PIDS) n = MAX_PIDS;
    for (int i = 0; i < n; i++) {
        char path[1024];
        if (contains(known, known_count, pids[i]) || proc_pidpath(pids[i], path, sizeof path) <= 0) continue;
        if (is_widget_extension(path) && widget_count < MAX_PIDS) {
            seen_at[widget_count] = now();
            widgets[widget_count++] = pids[i];
        }
    }
    int alive = 0;
    for (int i = 0; i < widget_count; i++)
        if (contains(pids, n, widgets[i])) {
            seen_at[alive] = seen_at[i];
            widgets[alive++] = widgets[i];
        }
    widget_count = alive;
    // A process that has not executed its image yet has launchd's path, or xpcproxy's (which launchd starts to
    // become an extension): leave it to be looked at again, or a widget scanned too early is never raised.
    known_count = 0;
    for (int i = 0; i < n; i++) {
        char path[1024];
        if (proc_pidpath(pids[i], path, sizeof path) > 0 && strcmp(path, "/sbin/launchd") &&
            strcmp(path, "/usr/libexec/xpcproxy"))
            known[known_count++] = pids[i];
    }
}

int main(void) {
    int queue = kqueue();
    struct kevent change;
    EV_SET(&change, 1, EVFILT_PROC, EV_ADD | EV_CLEAR, NOTE_FORK, 0, NULL);
    bool events = queue >= 0 && kevent(queue, &change, 1, NULL, 0, NULL) == 0;
    int settling = 0;      // scans still to run after a spawn, while the new image comes up
    for (;;) {
        scan();
        bool young = false;
        for (int i = 0; i < widget_count; i++) {
            memorystatus_control(SET_TASK_LIMIT, widgets[i], LIMIT_MB, NULL, 0);
            young |= now() - seen_at[i] < STARTUP_SECONDS;
        }
        // While a widget starts it grows fast and the system reapplies its own limit: look every few milliseconds.
        struct timespec pause = {0, young ? 3 * 1000 * 1000 : widget_count ? 50 * 1000 * 1000 : 100 * 1000 * 1000};
        struct kevent event;
        if (!events) {
            usleep(young ? 3 * 1000 : widget_count ? 50 * 1000 : 250 * 1000);
        } else if (widget_count || settling) {
            if (kevent(queue, NULL, 0, &event, 1, &pause) > 0) settling = 30;
            else if (settling) settling--;
        } else if (kevent(queue, NULL, 0, &event, 1, NULL) > 0) {
            settling = 30;
        }
    }
}
