// swift_task_deinitOnExecutor (SE-0371 isolated deinit) on iOS 16's libswift_Concurrency.
//
// Port of swift_task_deinitOnExecutorImpl (Actor.cpp, swift-6.4.2): run the work inline if already on the
// executor, otherwise enqueue a small job that runs it. Apple's default-actor try-lock shortcut needs
// internals iOS 16 does not export, so that case is enqueued too (this relies on the runtime deferring the
// deallocation of a default actor that is still running a job; not verified on iOS 16). Task-local lookups are
// not suppressed inside an inline deinit.
//
// Unlike a job run by an actor, a job sent to the main or a global dispatch queue is run by libdispatch, which
// treats the job as a dispatch object and reads do_type / do_invoke from its metadata. The metadata therefore
// has the full layout of Task.cpp's jobHeapMetadata (DispatchClassMetadata).
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
#include <stdlib.h>

typedef struct { void *identity; uintptr_t implementation; } ExecutorRef;
typedef __attribute__((swiftcall)) void (*DeinitWork)(void *object);

extern __attribute__((swiftcall)) void swift_task_enqueue(void *job, ExecutorRef executor);
extern __attribute__((swiftcall)) void swift_job_run(void *job, ExecutorRef executor);
extern __attribute__((swiftcall)) bool swift_task_isCurrentExecutor(ExecutorRef executor);
extern __attribute__((swiftcall)) void *swift_task_getCurrent(void);
extern __attribute__((swiftcall)) size_t swift_task_currentPriority(void *task);
extern __attribute__((swiftcall)) size_t swift_task_getCurrentThreadPriority(void);

typedef struct DeinitJob {
    const void *metadata;              // HeapObject
    uint64_t refCounts;
    void *schedulerPrivate[2];
    uint32_t flags;                    // JobFlags: kind | priority << 8
    uint32_t id;
    void *voucher;
    void *reserved;
    __attribute__((swiftasynccall)) void (*run)(struct DeinitJob *);
    void *object;                      // from here on: ours
    DeinitWork work;
    ExecutorRef executor;
} DeinitJob;

enum { kJobKindIsolatedDeinit = 196, kMetadataKindJob = 0x503, kDispatchSwiftObjectType = 1 };

static void dispatchInvoke(void *object, void *unused, uint32_t flags) {
    (void)unused; (void)flags;
    DeinitJob *job = object;
    swift_job_run(job, job->executor);
}

// FullMetadata<DispatchClassMetadata>; the job's metadata pointer is &kind.
struct JobMetadata {
    const void *typeLayout, *destroy, *valueWitnesses;
    uintptr_t kind;
    const void *opaque, *opaqueObjC[3];
    unsigned long dispatchType;
    void (*dispatchInvoke)(void *, void *, uint32_t);
};

static const struct JobMetadata kJobMetadata = {
    .kind = kMetadataKindJob,
    .dispatchType = kDispatchSwiftObjectType,
    .dispatchInvoke = dispatchInvoke,
};

__attribute__((swiftasynccall))
static void runDeinit(DeinitJob *job) {
    void *object = job->object;
    DeinitWork work = job->work;
    free(job);
    work(object);
}

__attribute__((swiftcall, visibility("default")))
void swift_task_deinitOnExecutor(void *object, DeinitWork work, ExecutorRef executor, size_t flags) {
    (void)flags;
    // Swift 6 marks "complex equality" executors with bit 1 of the implementation word; iOS 16 does not know it.
    executor.implementation &= ~(uintptr_t)2;
    if (swift_task_isCurrentExecutor(executor)) {
        work(object);
        return;
    }
    void *task = swift_task_getCurrent();
    size_t priority = task ? swift_task_currentPriority(task) : swift_task_getCurrentThreadPriority();
    DeinitJob *job = calloc(1, sizeof(*job));          // 16-byte aligned, as Job requires
    if (!job) abort();
    job->metadata = &kJobMetadata.kind;
    job->refCounts = 0x80000004ffffffffull;            // immortal
    job->flags = (uint32_t)kJobKindIsolatedDeinit | ((uint32_t)(priority & 0xff) << 8);
    job->run = runDeinit;
    job->object = object;
    job->work = work;
    job->executor = executor;
    swift_task_enqueue(job, executor);
}
