// Controls slice: late-bound access to classes that iOS 16 lacks (see Controls.h).
//
// Swift extensions in Controls_*.swift construct these objects through the functions below rather than by
// type, so the UIKit seam never takes a link-time dependency on a class symbol that no slice defines. When the
// class implements the real factory (a seam slice may), it is used; otherwise a plain instance is created and
// the arguments are remembered so they can be read back.
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import "Controls.h"

static const void *kEncoreZoomOptionsKey = &kEncoreZoomOptionsKey;
static const void *kEncoreZoomProviderKey = &kEncoreZoomProviderKey;
static const void *kEncoreMenuPreviewKey = &kEncoreMenuPreviewKey;
static const void *kEncoreMenuKey = &kEncoreMenuKey;
static const void *kEncorePreviewViewKey = &kEncorePreviewViewKey;
static const void *kEncoreBackgroundKey = &kEncoreBackgroundKey;

// A bare instance of a class whose designated initializer may be marked unavailable in its header.
static id encoreBareInstance(Class cls) {
    id instance = [cls alloc];
    SEL init = @selector(init);
    if ([instance respondsToSelector:init]) instance = ((id (*)(id, SEL))objc_msgSend)(instance, init);
    return instance;
}

id EncoreMakeZoomTransition(Class cls, id options, id sourceViewProvider) {
    if (!cls) return nil;
    SEL factory = NSSelectorFromString(@"zoomWithOptions:sourceViewProvider:");
    if ([cls respondsToSelector:factory])
        return ((id (*)(Class, SEL, id, id))objc_msgSend)(cls, factory, options, sourceViewProvider);
    id transition = encoreBareInstance(cls);
    objc_setAssociatedObject(transition, kEncoreZoomOptionsKey, options, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(transition, kEncoreZoomProviderKey, sourceViewProvider, OBJC_ASSOCIATION_COPY_NONATOMIC);
    return transition;
}

id EncoreMakeTextItemMenuPreview(UIView *view) {
    Class cls = NSClassFromString(@"UITextItemMenuPreview");
    if (!cls) return nil;
    if (!view) {
        SEL factory = NSSelectorFromString(@"defaultPreview");
        if ([cls respondsToSelector:factory]) return ((id (*)(Class, SEL))objc_msgSend)(cls, factory);
    } else {
        SEL initView = NSSelectorFromString(@"initWithView:");
        id instance = [cls alloc];
        if ([instance respondsToSelector:initView]) return ((id (*)(id, SEL, id))objc_msgSend)(instance, initView, view);
    }
    id preview = encoreBareInstance(cls);
    objc_setAssociatedObject(preview, kEncorePreviewViewKey, view, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return preview;
}

id EncoreMakeTextItemMenuConfiguration(id preview, id menu) {
    Class cls = NSClassFromString(@"UITextItemMenuConfiguration");
    if (!cls) return nil;
    SEL factory = NSSelectorFromString(@"configurationWithPreview:menu:");
    if ([cls respondsToSelector:factory])
        return ((id (*)(Class, SEL, id, id))objc_msgSend)(cls, factory, preview, menu);
    id configuration = encoreBareInstance(cls);
    objc_setAssociatedObject(configuration, kEncoreMenuPreviewKey, preview, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(configuration, kEncoreMenuKey, menu, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return configuration;
}

void EncoreSetLaunchOptionsBackground(id options, id background) {
    SEL setter = NSSelectorFromString(@"setBackground:");
    if ([options respondsToSelector:setter]) {
        ((void (*)(id, SEL, id))objc_msgSend)(options, setter, background);
        return;
    }
    objc_setAssociatedObject(options, kEncoreBackgroundKey, background, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

id EncoreGetLaunchOptionsBackground(id options) {
    SEL getter = NSSelectorFromString(@"background");
    if ([options respondsToSelector:getter]) return ((id (*)(id, SEL))objc_msgSend)(options, getter);
    return objc_getAssociatedObject(options, kEncoreBackgroundKey);
}

@implementation UITextItemMenuConfiguration (EncoreControls)
- (instancetype)initEncoreWithPreview:(id)preview menu:(UIMenu *)menu {
    self = EncoreMakeTextItemMenuConfiguration(preview, menu);
    return self;
}
@end
