#import <UIKit/UIKit.h>
#include <objc/message.h>
#include <objc/runtime.h>

// iOS 17 trait-change registration on iOS 16. Registrations are kept on the
// owner (view, view controller, presentation controller or window scene) and
// notified from -traitCollectionDidChange:, which is wrapped once on each of
// those base classes. Nothing is added to the app's view hierarchy.

@interface EncoreTraitRegistration : NSObject
@property (nonatomic, weak) id owner;
@property (nonatomic, copy) void (^handler)(UITraitCollection *, UITraitCollection *);
@end
@implementation EncoreTraitRegistration
@end

static const void *kRegistrationsKey = &kRegistrationsKey;

static NSMutableArray<EncoreTraitRegistration *> *registrations(id owner, BOOL create) {
    NSMutableArray *list = objc_getAssociatedObject(owner, kRegistrationsKey);
    if (!list && create) {
        list = [NSMutableArray array];
        objc_setAssociatedObject(owner, kRegistrationsKey, list, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return list;
}

static void notifyRegistrations(id owner, UITraitCollection *previous) {
    NSArray<EncoreTraitRegistration *> *list = [registrations(owner, NO) copy];
    if (!list.count) return;
    UITraitCollection *now = [(id<UITraitEnvironment>)owner traitCollection];
    if (!previous || !now || [now isEqual:previous]) return;
    for (EncoreTraitRegistration *registration in list) {
        if (registration.handler) registration.handler(previous, now);
    }
}

static void wrapTraitCollectionDidChange(Class cls) {
    SEL sel = @selector(traitCollectionDidChange:);
    Method method = class_getInstanceMethod(cls, sel);
    if (!method) return;
    // Wrap the implementation the class itself defines (add one if inherited).
    IMP original = method_getImplementation(method);
    id block = ^(id self, UITraitCollection *previous) {
        ((void (*)(id, SEL, UITraitCollection *))original)(self, sel, previous);
        notifyRegistrations(self, previous);
    };
    IMP wrapper = imp_implementationWithBlock(block);
    if (!class_addMethod(cls, sel, wrapper, method_getTypeEncoding(method)))
        method_setImplementation(class_getInstanceMethod(cls, sel), wrapper);
}

static void installTraitNotifications(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        for (Class cls in @[UIView.class, UIViewController.class,
                            UIPresentationController.class, UIWindowScene.class])
            wrapTraitCollectionDidChange(cls);
    });
}

NSObject *encoreObserveTraits(id<UITraitEnvironment> owner,
                              void (^handler)(UITraitCollection *, UITraitCollection *)) {
    installTraitNotifications();
    EncoreTraitRegistration *registration = [EncoreTraitRegistration new];
    registration.handler = handler;
    registration.owner = owner;
    if (owner) [registrations(owner, YES) addObject:registration];
    return registration;
}

void encoreStopObservingTraits(NSObject *token) {
    if (![token isKindOfClass:EncoreTraitRegistration.class]) return;
    EncoreTraitRegistration *registration = (EncoreTraitRegistration *)token;
    registration.handler = nil;
    id owner = registration.owner;
    if (owner) [registrations(owner, NO) removeObjectIdenticalTo:registration];
}

// The Objective-C spellings of the same iOS 17 API (-registerForTraitChanges:withHandler: and friends),
// added to the classes that own trait environments when this iOS does not have them.
static id registerWithHandler(id self, SEL _cmd, NSArray *traits, void (^handler)(id, UITraitCollection *)) {
    __weak id weakOwner = self;
    return encoreObserveTraits(self, ^(UITraitCollection *previous, UITraitCollection *now) {
        id owner = weakOwner;
        if (owner && handler) handler(owner, previous);
    });
}

static id registerWithTarget(id self, SEL _cmd, NSArray *traits, id target, SEL action) {
    __weak id weakOwner = self;
    __weak id weakTarget = target;
    return encoreObserveTraits(self, ^(UITraitCollection *previous, UITraitCollection *now) {
        id owner = weakOwner, receiver = weakTarget;
        if (!owner || !receiver || ![receiver respondsToSelector:action]) return;
        NSMethodSignature *signature = [receiver methodSignatureForSelector:action];
        if (signature.numberOfArguments > 3) ((void (*)(id, SEL, id, id))objc_msgSend)(receiver, action, owner, previous);
        else if (signature.numberOfArguments > 2) ((void (*)(id, SEL, id))objc_msgSend)(receiver, action, owner);
        else ((void (*)(id, SEL))objc_msgSend)(receiver, action);
    });
}

static void unregisterTraitChanges(id self, SEL _cmd, id token) { encoreStopObservingTraits(token); }

__attribute__((constructor))
static void installObjectiveCTraitRegistration(void) {
    for (Class cls in @[UIView.class, UIViewController.class, UIPresentationController.class, UIWindowScene.class]) {
        if ([cls instancesRespondToSelector:@selector(registerForTraitChanges:withHandler:)]) continue;
        class_addMethod(cls, @selector(registerForTraitChanges:withHandler:), (IMP)registerWithHandler, "@@:@@?");
        class_addMethod(cls, @selector(registerForTraitChanges:withTarget:action:), (IMP)registerWithTarget, "@@:@@:");
        class_addMethod(cls, @selector(unregisterForTraitChanges:), (IMP)unregisterTraitChanges, "v@:@");
    }
}
