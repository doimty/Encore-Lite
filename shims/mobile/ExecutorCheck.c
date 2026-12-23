// swift_task_isCurrentExecutor that recognizes the dispatch-queue executor.
//
// iOS 16 has no `DispatchSerialQueue: SerialExecutor`, so EncoreApps16 supplies
// the executor for Swift 6 actors that run on a dispatch queue
// (EncoreQueueExecutor: a class holding the queue, whose tasks run as async
// blocks on that queue). Swift 6 clients assume isolation with
// `assumeIsolated`, which asks the runtime whether the current thread is
// running on the actor's executor. The Swift 6 runtime answers that for a
// queue executor by comparing against the current dispatch queue. The iOS 16
// runtime only compares task executors, so it says "no" and the client traps
// with "Incorrect actor executor assumption".
//
// Rewritten apps reach this wrapper through shims/mobile/forced.txt. It asks the
// original runtime first and only adds the queue comparison for our executor.
#include <dispatch/dispatch.h>
#include <dlfcn.h>
#include <objc/runtime.h>
#include <stdbool.h>
#include <stdint.h>
#include <string.h>

typedef struct {
    void *identity;
    uintptr_t implementation;
} ExecutorRef;

enum { kDefaultActorFlag = 1 };
// EncoreQueueExecutor: isa, refcount, then the stored `queue`.
enum { kQueueFieldOffset = 16 };

static bool (*originalIsCurrent)(ExecutorRef);
static dispatch_queue_t (*currentQueue)(void);

static bool isQueueExecutor(void *object) {
    const char *name = object_getClassName((id)object);
    return name && strstr(name, "EncoreQueueExecutor") != NULL;
}

__attribute__((visibility("default")))
bool swift_task_isCurrentExecutor(ExecutorRef executor) {
    if (!originalIsCurrent) {
        void *concurrency = dlopen("/usr/lib/swift/libswift_Concurrency.dylib", RTLD_LAZY | RTLD_NOLOAD);
        originalIsCurrent = (bool (*)(ExecutorRef))(concurrency ? dlsym(concurrency, "swift_task_isCurrentExecutor") : 0);
        // dispatch_get_current_queue is unavailable to compile against but still exported.
        currentQueue = (dispatch_queue_t (*)(void))dlsym(RTLD_DEFAULT, "dispatch_get_current_queue");
    }
    if (originalIsCurrent && originalIsCurrent(executor)) return true;
    if (!executor.identity || !executor.implementation || (executor.implementation & kDefaultActorFlag))
        return false;
    if (!currentQueue || !isQueueExecutor(executor.identity)) return false;
    dispatch_queue_t queue = *(dispatch_queue_t *)((char *)executor.identity + kQueueFieldOffset);
    return queue != NULL && currentQueue() == queue;
}
