// A SwiftUI root can feed layout requests back into the same Core Animation
// commit hundreds of times. Let UIKit make progress, then carry outstanding
// requests to the next frame. Only defer repeated passes at a stable size.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>

@interface EncoreHostPasses : NSObject {
@public
    NSUInteger passes;
    CGSize size;
    BOOL pending;
    Class wrapper;
    BOOL root;
}
@end
@implementation EncoreHostPasses
@end

static char passesKey, classKey, sceneKey;

// A second full-window host can inherit the concrete root's methods.
// Exclude embedded controls and windows in unrelated scenes.
static BOOL fullHost(UIView *view) {
    UIWindow *window = view.window;
    if (!window || !CGSizeEqualToSize(view.bounds.size, window.bounds.size)) return NO;
    id scope = window.windowScene ?: (id)window;
    return objc_getAssociatedObject(scope, &sceneKey) != nil;
}

static void wrapHostMethod(Class cls, SEL selector, BOOL isLayout) {
    Method method = class_getInstanceMethod(cls, selector);
    void (*original)(UIView *, SEL) = (void *)method_getImplementation(method);
    IMP wrapped = imp_implementationWithBlock(^(UIView *view) {
        EncoreHostPasses *state = NSThread.isMainThread
            ? objc_getAssociatedObject(view, &passesKey) : nil;
        if (NSThread.isMainThread && (!state || !state->root) &&
            (state || isLayout) && !fullHost(view)) {
            original(view, selector);
            return;
        }
        if (!state && isLayout && NSThread.isMainThread) {
            state = [EncoreHostPasses new];
            state->wrapper = cls;
            objc_setAssociatedObject(view, &passesKey, state, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        // A separately registered subclass can call its wrapped superclass.
        // Count the pass only at the first wrapper for this instance.
        if (state && state->wrapper == cls) {
            CGSize size = view.bounds.size;
            if (isLayout) {
                if (!state->passes) {
                    __weak UIView *host = view;
                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 16 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
                        BOOL pending = state->pending;
                        state->pending = NO;
                        state->passes = 0;
                        if (pending) [host setNeedsLayout];
                    });
                }
                if (!CGSizeEqualToSize(size, state->size)) {
                    state->size = size;
                    state->passes = 0;
                }
                if (++state->passes > 4) {
                    state->pending = YES;
                    return;
                }
            } else if (state->passes >= 4 && CGSizeEqualToSize(size, state->size)) {
                state->pending = YES;
                return;
            }
        }
        original(view, selector);
    });
    // Add inherited methods on this concrete class only. Replacing a
    // superclass implementation would affect unrelated UIKit views.
    if (!class_addMethod(cls, selector, wrapped, method_getTypeEncoding(method)))
        class_replaceMethod(cls, selector, wrapped, method_getTypeEncoding(method));
}

void encoreTrackHostingLayout(UIView *view) {
    if (!view || !NSThread.isMainThread) return;
    Class cls = object_getClass(view);
    if (![NSStringFromClass(cls) containsString:@"HostingView"]) return;
    id scope = view.window.windowScene ?: (id)view.window;
    if (scope) objc_setAssociatedObject(scope, &sceneKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    EncoreHostPasses *existing = objc_getAssociatedObject(view, &passesKey);
    if (existing) {
        existing->root = YES;
        return;
    }
    if (!objc_getAssociatedObject(cls, &classKey)) {
        wrapHostMethod(cls, @selector(layoutSubviews), YES);
        wrapHostMethod(cls, @selector(setNeedsLayout), NO);
        objc_setAssociatedObject(cls, &classKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    EncoreHostPasses *root = [EncoreHostPasses new];
    root->wrapper = cls;
    root->root = YES;
    objc_setAssociatedObject(view, &passesKey, root, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
