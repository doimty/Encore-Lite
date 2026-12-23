// Observation reads can occur outside a SwiftUI update. Never ask for
// the current attribute unless SwiftUI has installed a subgraph.
#include <dlfcn.h>
#include <stdint.h>
#include <pthread.h>
#include <CoreFoundation/CoreFoundation.h>
#include <fcntl.h>
#include <stdio.h>
#include <unistd.h>

// Diagnostic: /private/var/tmp/encore-log-observation also records how each refresh went.
static void refreshLog(const char *fmt, uint64_t a, uint64_t b, uint64_t c) {
    if (access("/private/var/tmp/encore-log-observation", F_OK)) return;
    FILE *f = fopen("/private/var/tmp/encore-observation.txt", "a");
    if (!f) return;
    fprintf(f, fmt, (unsigned long long)a, (unsigned long long)b, (unsigned long long)c);
    fputc('\n', f);
    fclose(f);
}

typedef struct { uint32_t id, seed; } Weak;
static const uint32_t *none;

static uint32_t (*current)(void);
static uintptr_t (*clearUpdate)(void);
static void (*setUpdate)(uintptr_t);
static Weak (*create)(uint32_t);
static uint32_t (*resolve)(Weak);
static void (*invalidateValue)(uint32_t);
static CFTypeRef (*graphFor)(uint32_t);
static void (*needsUpdate)(CFTypeRef);

static void loadGraph(void) {
    CFTypeRef (*makeGraph)(void) = dlsym(RTLD_DEFAULT, "AGGraphCreate");
    if (!makeGraph) return;
    CFTypeRef bootstrap = makeGraph();
    if (!bootstrap) return;
    CFRelease(bootstrap);
    clearUpdate = dlsym(RTLD_DEFAULT, "AGGraphClearUpdate");
    setUpdate = dlsym(RTLD_DEFAULT, "AGGraphSetUpdate");
    current = dlsym(RTLD_DEFAULT, "AGGraphGetCurrentAttribute");
    none = dlsym(RTLD_DEFAULT, "AGAttributeNil");
    create = dlsym(RTLD_DEFAULT, "AGCreateWeakAttribute");
    resolve = dlsym(RTLD_DEFAULT, "AGWeakAttributeGetAttribute");
    invalidateValue = dlsym(RTLD_DEFAULT, "AGGraphInvalidateValue");
    graphFor = dlsym(RTLD_DEFAULT,"AGGraphGetAttributeGraph");
    needsUpdate = dlsym(RTLD_DEFAULT,"AGGraphSetNeedsUpdate");
}

uint64_t encoreViewReader(void) {
    if (!pthread_main_np()) return 0;
    static pthread_once_t once = PTHREAD_ONCE_INIT;
    pthread_once(&once, loadGraph);
    if (!clearUpdate || !setUpdate || !current || !none || !create || !resolve) return 0;
    uintptr_t saved = clearUpdate();
    uintptr_t update = saved & ~(uintptr_t)1;
    if (!update) {
        setUpdate(saved);
        return 0;
    }
    setUpdate(update);
    uint32_t attr = current();
    setUpdate(saved);
    if (!attr || attr == *none) return 0;
    Weak handle = create(attr);
    return ((uint64_t)handle.seed << 32) | handle.id;
}

void encoreRefreshReader(uint64_t reader) {
    if (!pthread_main_np() || !reader || !resolve || !none) return;
    uint32_t attr = resolve((Weak){(uint32_t)reader, (uint32_t)(reader >> 32)});
    refreshLog("refresh reader=%llu attr=%llx none=%llx", reader, attr, *none);
    if (attr && attr != *none) {
        extern void encoreNudgeHostingViews(void);
        extern _Bool encoreSignalForView(uint64_t);
        if (encoreSignalForView(reader)) {
            refreshLog("  signalled reader %llu%.0llu%.0llu", reader, 0, 0);
            encoreNudgeHostingViews();
            return;
        }
        if (!invalidateValue || (attr & 3)) { refreshLog("  skipped attr&3 %llx%.0llu%.0llu", attr, 0, 0); return; }
        invalidateValue(attr);
        if (graphFor && needsUpdate) {
           CFTypeRef graph=graphFor(attr);
           refreshLog("  invalidated; graph=%llx%.0llu%.0llu", (uint64_t)(uintptr_t)graph, 0, 0);
           if (graph) needsUpdate(graph);
        }
        encoreNudgeHostingViews();
    }
}
