#import <Foundation/Foundation.h>
#import <objc/runtime.h>

// Before iOS 17 the layer itself implements AVQueuedSampleBufferRendering.
// Keep enqueue, backpressure, timebase and synchronizer identity on that
// same object. A separate renderer would never feed the displayed layer.
@protocol EncoreLegacyVideoLayer
- (void)flush;
- (void)flushAndRemoveImage;
@end

static id legacyRenderer(id layer, SEL command) {
    return layer;
}

static void flushRenderer(id<EncoreLegacyVideoLayer> layer, SEL command, BOOL remove,
                          void (^completion)(void)) {
    if (remove) [layer flushAndRemoveImage];
    else [layer flush];
    if (completion) dispatch_async(dispatch_get_global_queue(QOS_CLASS_DEFAULT, 0), completion);
}

__attribute__((constructor))
static void installSampleBufferRenderer(void) {
    Class layer = objc_getClass("AVSampleBufferDisplayLayer");
    SEL renderer = sel_registerName("sampleBufferRenderer");
    if (!layer || class_getInstanceMethod(layer, renderer)) return;
    class_addMethod(layer, sel_registerName("flushWithRemovalOfDisplayedImage:completionHandler:"),
                    (IMP)flushRenderer, "v@:B@?");
    class_addMethod(layer, renderer, (IMP)legacyRenderer, "@@:");
}
