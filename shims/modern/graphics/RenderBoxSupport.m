// RenderBox 27 reports GPUs older than iOS 27 supports (the A11) as unsupported, so SwiftUI 27 draws everything with
// Core Graphics, which drops every custom shader (colorEffect, layerEffect, canvas shader filters). Report the GPU
// as supported and hand RenderBox a device for it. Its gradient and custom-effect functions name optional visible
// functions that iOS 27's compiler drops when unused and iOS 16's wants resolved: link a stand-in when it asks.
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#import <dlfcn.h>
#import <objc/message.h>
#import <objc/runtime.h>

typedef id (*EncorePipeline)(id, SEL, id, NSError **);
typedef id (*EncorePipelineReflected)(id, SEL, id, NSUInteger, id *, NSError **);
static EncorePipeline EncoreBuild;
static EncorePipelineReflected EncoreBuildReflected;
static id (*EncoreSharedDefaultDevice)(id, SEL);

// A function with the signature of RenderBox's custom_fn / custom_blend that returns the colour it was given.
static id EncoreStandIn(id device, NSString *name) {
    static NSMutableDictionary *made;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ made = [NSMutableDictionary new]; });
    @synchronized (made) {
        if (made[name]) return made[name];
        NSString *source = [NSString stringWithFormat:@"#include <metal_stdlib>\nusing namespace metal;\n"
            "[[visible]] half4 %@(float2 position, half4 color, constant void *a, device void *b, device void *c, "
            "device void *d, device void *e) { return color; }\n", name];
        MTLCompileOptions *options = [NSClassFromString(@"MTLCompileOptions") new];
        options.languageVersion = MTLLanguageVersion2_4;
        NSError *error = nil;
        id<MTLLibrary> library = [(id<MTLDevice>)device newLibraryWithSource:source options:options error:&error];
        id<MTLFunction> function = [library newFunctionWithName:name];
        if (!function) NSLog(@"encore: no stand-in for %@: %@", name, error.localizedDescription);
        else made[name] = function;
        return function;
    }
}

// A copy of `descriptor` with the stand-in the error names linked in, or nil if that is not what failed.
static id EncoreRepair(id device, id descriptor, NSError *error) {
    NSString *text = error.localizedDescription;
    NSString *name = [text containsString:@"unresolved visible function reference: custom_blend"] ? @"custom_blend"
                   : [text containsString:@"unresolved visible function reference: custom_fn"] ? @"custom_fn" : nil;
    if (!name || ![descriptor isKindOfClass:NSClassFromString(@"MTLRenderPipelineDescriptor")]) return nil;
    MTLRenderPipelineDescriptor *pipeline = descriptor;
    MTLLinkedFunctions *linked = pipeline.fragmentLinkedFunctions ? [pipeline.fragmentLinkedFunctions copy]
                                                                  : [NSClassFromString(@"MTLLinkedFunctions") new];
    for (id<MTLFunction> function in linked.privateFunctions)
        if ([function.name isEqualToString:name]) return nil;
    id function = EncoreStandIn(device, name);
    if (!function) return nil;
    linked.privateFunctions = [(linked.privateFunctions ?: @[]) arrayByAddingObject:function];
    MTLRenderPipelineDescriptor *repaired = [pipeline copy];
    repaired.fragmentLinkedFunctions = linked;
    return repaired;
}

static id EncoreBuildPipeline(id device, SEL selector, id descriptor, NSError **error) {
    NSError *failure = nil;
    id state = EncoreBuild(device, selector, descriptor, &failure);
    for (id next = descriptor; !state && (next = EncoreRepair(device, next, failure)); ) {
        failure = nil;
        state = EncoreBuild(device, selector, next, &failure);
    }
    if (error) *error = failure;
    return state;
}

static id EncoreBuildPipelineReflected(id device, SEL selector, id descriptor, NSUInteger options, id *reflection,
                                       NSError **error) {
    NSError *failure = nil;
    id state = EncoreBuildReflected(device, selector, descriptor, options, reflection, &failure);
    for (id next = descriptor; !state && (next = EncoreRepair(device, next, failure)); ) {
        failure = nil;
        state = EncoreBuildReflected(device, selector, next, options, reflection, &failure);
    }
    if (error) *error = failure;
    return state;
}

static BOOL EncoreRenderBoxSupported(id self, SEL selector) { return YES; }

// Runs only where RenderBox has no device of its own, so GPUs it supports are left alone.
static id EncoreDefaultRenderDevice(id self, SEL selector) {
    id found = EncoreSharedDefaultDevice(self, selector);
    if (found) return found;
    static id device;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        id (*create)(void) = (id (*)(void))dlsym(RTLD_DEFAULT, "MTLCreateSystemDefaultDevice");
        id metal = create ? create() : nil;
        if (!metal) return;
        Class cls = object_getClass(metal);
        Method method = class_getInstanceMethod(cls, sel_registerName("newRenderPipelineStateWithDescriptor:error:"));
        if (method) EncoreBuild = (EncorePipeline)method_setImplementation(method, (IMP)EncoreBuildPipeline);
        method = class_getInstanceMethod(cls, sel_registerName("newRenderPipelineStateWithDescriptor:options:reflection:error:"));
        if (method)
            EncoreBuildReflected = (EncorePipelineReflected)method_setImplementation(method, (IMP)EncoreBuildPipelineReflected);
        // RenderBox's precompiled archive has nothing for such a GPU, and holding it open locks a file outside the
        // app's container: the system kills a suspended app that does (0xdead10cc).
        setenv("RB_USE_BINARY_ARCHIVE", "0", 1);
        device = ((id (*)(id, SEL, id))objc_msgSend)(self, sel_registerName("sharedDevice:"), metal);
    });
    return device;
}

// The system's RenderBox may be loaded too and has classes of the same names: take the ported image's own.
__attribute__((constructor)) static void EncoreSupportRenderBox(void) {
    void *image = dlopen("/usr/lib/encore27/RenderBox.framework/RenderBox", RTLD_NOLOAD | RTLD_LAZY);
    Class device = image ? (__bridge Class)dlsym(image, "OBJC_CLASS_$_RBDevice") : Nil;
    Method supported = device ? class_getClassMethod(device, sel_registerName("isSupported")) : NULL;
    Method shared = device ? class_getClassMethod(device, sel_registerName("sharedDefaultDevice")) : NULL;
    if (!supported || !shared) return;
    method_setImplementation(supported, (IMP)EncoreRenderBoxSupported);
    EncoreSharedDefaultDevice = (id (*)(id, SEL))method_setImplementation(shared, (IMP)EncoreDefaultRenderDevice);
}
