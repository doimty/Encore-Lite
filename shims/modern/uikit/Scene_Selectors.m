// Private selectors of UIKitCore 27 (scene and scroll clusters) that SwiftUI 27 sends or overrides-and-calls-super.
//
// Each is added to the iOS 16 class only when that class lacks it (the pattern of shims/mobile/UIKitSelectors.m), so
// a selector iOS 16 has keeps its own implementation. The bodies live as methods of a donor class, so ARC applies
// the right ownership rules (the init-family ones in particular), and their implementations are copied across.
//
// The Host slice drives _sceneRegionsDidChange, _safeAreaCornerInsetsDidChange and _contentMarginsDidChange
// from the matching iOS 16 callbacks; the base implementations here do nothing, so that SwiftUI's overrides can
// call super.
#import "Scene.h"
#import <objc/runtime.h>

static const void *kSuspendDepthKey = &kSuspendDepthKey;
static const void *kHiddenPocketEdgesKey = &kHiddenPocketEdgesKey;
static const void *kPocketsEnabledKey = &kPocketsEnabledKey;
static const void *kPageSizeKey = &kPageSizeKey;
static const void *kAdjustsInsetKey = &kAdjustsInsetKey;

@interface EncoreSceneSelectorDonor : NSObject
@end

@implementation EncoreSceneSelectorDonor

// MARK: Notifications the Host slice may or may not drive; the base class has nothing to do.

- (void)encoreNothing {}

- (BOOL)encoreNo { return NO; }

- (void)encoreObserveScrollViewDidScroll:(UIScrollView *)scrollView {}

// MARK: UIScrollView

// SwiftUI brackets its own content offset and inset adjustments with these so that UIKit does not report them as
// user scrolling. iOS 16 reports them either way; the pairs are counted so unbalanced calls cannot go negative.
- (void)encoreSuspendDidScrollNotifications {
    NSInteger depth = [objc_getAssociatedObject(self, kSuspendDepthKey) integerValue];
    objc_setAssociatedObject(self, kSuspendDepthKey, @(depth + 1), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

- (void)encoreResumeDidScrollNotifications {
    NSInteger depth = [objc_getAssociatedObject(self, kSuspendDepthKey) integerValue];
    objc_setAssociatedObject(self, kSuspendDepthKey, depth > 1 ? @(depth - 1) : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

- (NSUInteger)encoreHiddenPocketEdges { return [objc_getAssociatedObject(self, kHiddenPocketEdgesKey) unsignedIntegerValue]; }

- (void)encoreSetHiddenPocketEdges:(NSUInteger)edges {
    objc_setAssociatedObject(self, kHiddenPocketEdgesKey, @(edges), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

- (BOOL)encorePocketsEnabled { return [objc_getAssociatedObject(self, kPocketsEnabledKey) boolValue]; }

- (void)encoreSetPocketsEnabled:(BOOL)enabled {
    objc_setAssociatedObject(self, kPocketsEnabledKey, @(enabled), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

- (CGSize)encorePageSize { return [objc_getAssociatedObject(self, kPageSizeKey) CGSizeValue]; }

- (void)encoreSetPageSize:(CGSize)size {
    objc_setAssociatedObject(self, kPageSizeKey, [NSValue valueWithCGSize:size], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

- (BOOL)encoreAdjustsContentInsetWhenScrollDisabled { return [objc_getAssociatedObject(self, kAdjustsInsetKey) boolValue]; }

- (void)encoreSetAdjustsContentInsetWhenScrollDisabled:(BOOL)adjusts {
    objc_setAssociatedObject(self, kAdjustsInsetKey, @(adjusts), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

- (double)encoreZeroVelocity { return 0; }

- (void)encoreAutoScrollFromPoint:(CGPoint)point {}

// MARK: UISceneConfiguration

// The role-based initializers SwiftUI's scene bridging uses; the delegate wrapper and bridging identifier only
// matter to the iOS 27 scene delegate dispatch.
- (instancetype)initEncoreWithRole:(UISceneSessionRole)role bridgingID:(id)bridgingID sceneDelegateWrapper:(id)wrapper {
    return [(UISceneConfiguration *)(id)self initWithName:nil sessionRole:role];
}

- (instancetype)initEncoreWithConfiguration:(UISceneConfiguration *)configuration sceneDelegateWrapper:(id)wrapper {
    UISceneConfiguration *copy = [(UISceneConfiguration *)(id)self initWithName:configuration.name sessionRole:configuration.role];
    copy.sceneClass = configuration.sceneClass;
    copy.delegateClass = configuration.delegateClass;
    copy.storyboard = configuration.storyboard;
    return copy;
}

+ (UISceneConfiguration *)encoreInternalConfigurationWithRole:(UISceneSessionRole)role
                                                   sceneClass:(Class)sceneClass
                                                delegateClass:(Class)delegateClass
                                                   bridgingID:(id)bridgingID
                                         sceneDelegateWrapper:(id)wrapper {
    UISceneConfiguration *configuration = [[UISceneConfiguration alloc] initWithName:nil sessionRole:role];
    configuration.sceneClass = sceneClass;
    configuration.delegateClass = delegateClass;
    return configuration;
}
@end

typedef struct { const char *className; const char *selector; const char *donor; BOOL classMethod; } SceneSelector;

static const SceneSelector kSceneSelectors[] = {
    {"UIView", "_sceneRegionsDidChange", "encoreNothing", NO},
    {"UIView", "_safeAreaCornerInsetsDidChange", "encoreNothing", NO},
    {"UIView", "_contentMarginsDidChange", "encoreNothing", NO},
    {"UIView", "_shouldNotifyGeometryObservers", "encoreNo", NO},
    {"UIViewController", "_contentMarginsDidChange", "encoreNothing", NO},
    {"UIViewController", "_observeScrollViewDidScroll:", "encoreObserveScrollViewDidScroll:", NO},
    {"UINavigationController", "_contentMarginsDidChange", "encoreNothing", NO},

    {"UIScrollView", "_suspendDidScrollNotifications", "encoreSuspendDidScrollNotifications", NO},
    {"UIScrollView", "_resumeDidScrollNotifications", "encoreResumeDidScrollNotifications", NO},
    {"UIScrollView", "_hiddenPocketEdges", "encoreHiddenPocketEdges", NO},
    {"UIScrollView", "_setHiddenPocketEdges:", "encoreSetHiddenPocketEdges:", NO},
    {"UIScrollView", "_pocketsEnabled", "encorePocketsEnabled", NO},
    {"UIScrollView", "_setPocketsEnabled:", "encoreSetPocketsEnabled:", NO},
    {"UIScrollView", "_pageSize", "encorePageSize", NO},
    {"UIScrollView", "_setPageSize:", "encoreSetPageSize:", NO},
    {"UIScrollView", "_adjustsContentInsetWhenScrollDisabled", "encoreAdjustsContentInsetWhenScrollDisabled", NO},
    {"UIScrollView", "_setAdjustsContentInsetWhenScrollDisabled:", "encoreSetAdjustsContentInsetWhenScrollDisabled:", NO},
    {"UIScrollView", "_effectiveHorizontalVelocity", "encoreZeroVelocity", NO},
    {"UIScrollView", "_effectiveVerticalVelocity", "encoreZeroVelocity", NO},
    {"UIScrollView", "_stopAutoScroll", "encoreNothing", NO},
    {"UIScrollView", "_autoScrollFromPoint:", "encoreAutoScrollFromPoint:", NO},

    {"UISceneConfiguration", "_initWithRole:bridgingID:sceneDelegateWrapper:", "initEncoreWithRole:bridgingID:sceneDelegateWrapper:", NO},
    {"UISceneConfiguration", "_initWithConfiguration:sceneDelegateWrapper:", "initEncoreWithConfiguration:sceneDelegateWrapper:", NO},
    {"UISceneConfiguration", "_internalConfigurationWithRole:sceneClass:delegateClass:bridgingID:sceneDelegateWrapper:",
     "encoreInternalConfigurationWithRole:sceneClass:delegateClass:bridgingID:sceneDelegateWrapper:", YES},
};

__attribute__((constructor))
static void installSceneSelectors(void) {
    Class donor = [EncoreSceneSelectorDonor class];
    for (size_t i = 0; i < sizeof kSceneSelectors / sizeof *kSceneSelectors; i++) {
        const SceneSelector *entry = &kSceneSelectors[i];
        Class target = objc_getClass(entry->className);
        if (!target) continue;
        SEL selector = sel_registerName(entry->selector);
        SEL donorSelector = sel_registerName(entry->donor);
        Method source = entry->classMethod ? class_getClassMethod(donor, donorSelector) : class_getInstanceMethod(donor, donorSelector);
        if (!source) continue;
        Class destination = entry->classMethod ? object_getClass(target) : target;
        Method existing = entry->classMethod ? class_getClassMethod(target, selector) : class_getInstanceMethod(target, selector);
        if (existing) continue;
        class_addMethod(destination, selector, method_getImplementation(source), method_getTypeEncoding(source));
    }
}
