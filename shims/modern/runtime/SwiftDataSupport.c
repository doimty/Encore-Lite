// What the ported SwiftData, CoreData, RuntimeInternal and ReflectionInternal need from iOS 16's system libraries.
#include <CoreFoundation/CoreFoundation.h>
#include <dispatch/dispatch.h>
#include <stdlib.h>
#include <dlfcn.h>
#include <mach-o/dyld.h>
#include <mach-o/getsect.h>
#include <mach-o/loader.h>
#include <objc/runtime.h>
#include <string.h>
#include <stddef.h>
#include <stdint.h>

// ---- RuntimeInternal (dyld/objc SPI of iOS 18) --------------------------------------------------------------------
// The "section location info" is opaque to callers, who hand it back to _dyld_lookup_section_info; here it is the
// image header itself.
typedef void (*encore_load_image2)(const struct mach_header *, void *);
struct encore_section_info { void *buffer; size_t size; };

static encore_load_image2 loadImage2[8];
static int loadImage2Count;

static void deliverImage(const struct mach_header *mh, intptr_t slide) {
    for (int i = 0; i < loadImage2Count; i++) loadImage2[i](mh, (void *)mh);
}

void objc_addLoadImageFunc2(encore_load_image2 func) {
    if (loadImage2Count == 8) return;
    loadImage2[loadImage2Count++] = func;
    if (loadImage2Count == 1) {
        _dyld_register_func_for_add_image(deliverImage);      // also delivers every loaded image
        return;
    }
    for (uint32_t i = 0; i < _dyld_image_count(); i++) func(_dyld_get_image_header(i), (void *)_dyld_get_image_header(i));
}

struct encore_section_info _dyld_lookup_section_info(const struct mach_header *mh, void *info, int kind) {
    // enum _dyld_section_location_kind, Swift sections first
    static const char *const names[] = {"__swift5_protos", "__swift5_proto", "__swift5_types", "__swift5_replace",
                                        "__swift5_replac2", "__swift5_acfuncs"};
    struct encore_section_info result = {0, 0};
    if (kind < 0 || kind >= (int)(sizeof names / sizeof *names) || mh->magic != MH_MAGIC_64) return result;
    unsigned long size = 0;
    result.buffer = getsectiondata((const struct mach_header_64 *)mh, "__TEXT", names[kind], &size);
    result.size = size;
    return result;
}

// ---- CoreData 27 ---------------------------------------------------------------------------------------------------
// iOS 16's SQLite cannot switch a statement to EXPLAIN (debug logging only): report SQLITE_ERROR.
int sqlite3_stmt_explain(void *statement, int mode) { return 1; }

const CFStringRef NSFileProtectionCompleteWhenUserInactive = CFSTR("NSFileProtectionCompleteWhenUserInactive");

// CoreData 27 holds background database access through a RunningBoard assertion whose domain iOS 16 does not have;
// acquiring fails and the provider's grace period timer then crashes. It also carries the classic provider
// (UIApplication background tasks): allocate that one instead.
static Class baseProvider, classicProvider;

static id allocProvider(Class self, SEL _cmd) {
    Class cls = self == baseProvider ? classicProvider : self;
    class_getInstanceMethod(cls, sel_registerName("init"));        // realizes a class nothing has messaged yet
    return class_createInstance(cls, 0);
}

// Finds the two providers in CoreData 27 and swaps +alloc. Only once the Objective-C runtime has mapped the image:
// for a library loaded mid-run dyld's notification comes first, and asking for a method then is fatal. Returns
// whether the runtime was ready.
static int patchBackgroundProvider(const struct mach_header *mh, const char *path) {
    unsigned int names = 0;
    const char **mapped = objc_copyClassNamesForImage(path, &names);
    if (!mapped) return 0;
    free(mapped);
    Class base = NULL, classic = NULL;
    const char *segments[] = {"__DATA_CONST", "__DATA", "__DATA_DIRTY"};
    for (int s = 0; s < 3; s++) {
        unsigned long size = 0;
        const void **classes = (const void **)(void *)getsectiondata((const struct mach_header_64 *)mh, segments[s],
                                                                     "__objc_classlist", &size);
        for (unsigned long c = 0; classes && c < size / sizeof *classes; c++) {
            const char *name = class_getName((Class)classes[c]);
            if (!strcmp(name, "_PFBackgroundRuntimeProvider")) base = (Class)classes[c];
            if (!strcmp(name, "_PFClassicBackgroundRuntimeProvider")) classic = (Class)classes[c];
        }
    }
    Method alloc = base && classic ? class_getClassMethod(base, sel_registerName("alloc")) : NULL;
    if (alloc) {
        baseProvider = base;
        classicProvider = classic;
        method_setImplementation(alloc, (IMP)allocProvider);
    }
    return 1;
}

static const struct mach_header *pendingImage;
static const char *pendingPath;
static void patchLater(void *unused) { patchBackgroundProvider(pendingImage, pendingPath); }

static void useClassicBackgroundProvider(const struct mach_header *mh, intptr_t slide) {
    Dl_info image;
    if (baseProvider || !dladdr(mh, &image) || !image.dli_fname ||
        !strstr(image.dli_fname, "/usr/lib/encore27/CoreData.framework/")) return;
    if (patchBackgroundProvider(mh, image.dli_fname)) return;
    pendingImage = mh;
    pendingPath = image.dli_fname;
    dispatch_async_f(dispatch_get_main_queue(), NULL, patchLater);
}

__attribute__((constructor))
static void installCoreDataSupport(void) { _dyld_register_func_for_add_image(useClassicBackgroundProvider); }

// The Objective-C class symbol of Swift's __StaticArrayStorage is its metadata (shims/runtime/compat.c).
__asm__(".globl _OBJC_CLASS_$__TtCs20__StaticArrayStorage\n"
        ".set _OBJC_CLASS_$__TtCs20__StaticArrayStorage, _$ss20__StaticArrayStorageCN\n");

// ---- Executor.enqueue(UnownedJob) (the Swift 5.9 default implementation) -------------------------------------------
// iOS 16's Executor has only the enqueue(UnownedJob) requirement, so a conformance that implements the newer
// enqueue(ExecutorJob) reaches its implementation through this default. The newer requirement does not exist here to
// dispatch through; SwiftData's model executor is called by name.
extern __attribute__((swiftcall)) void swift_task_enqueueGlobal(void *job);
typedef __attribute__((swiftcall)) void (*encore_enqueue)(void *job, __attribute__((swift_context)) void *self);

__attribute__((swiftcall))
void encore_executor_enqueueUnowned(void *job, const void *selfType, const void *witnessTable,
                                    __attribute__((swift_context)) void *self)
    __asm__("_$sScFsE7enqueueyyScJF");

__attribute__((swiftcall))
void encore_executor_enqueueUnowned(void *job, const void *selfType, const void *witnessTable,
                                    __attribute__((swift_context)) void *self) {
    static encore_enqueue modelExecutor;
    static const void *modelExecutorType;
    if (!modelExecutor) {
        void *data = dlopen("/usr/lib/encore27/SwiftData.framework/SwiftData", RTLD_LAZY | RTLD_NOLOAD);
        if (data) {
            modelExecutorType = dlsym(data, "$s9SwiftData26DefaultSerialModelExecutorCN");
            modelExecutor = (encore_enqueue)dlsym(data, "$s9SwiftData26DefaultSerialModelExecutorC7enqueueyys11ExecutorJobVnF");
        }
    }
    if (modelExecutor && selfType == modelExecutorType) {
        modelExecutor(job, self);   // Executor is class-bound: self is the object
        return;
    }
    swift_task_enqueueGlobal(job);        // any other executor: run the job rather than lose it
}
