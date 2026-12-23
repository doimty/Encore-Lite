#import <UIKit/UIKit.h>
#import <objc/runtime.h>
// iOS 16 reports capture for a screen, before scene-specific capture existed.
bool encoreScreenCaptureStatus(void) {
    return UIScreen.mainScreen.isCaptured;
}

static NSInteger sceneCaptureState(id traits, SEL command) {
    return encoreScreenCaptureStatus() ? UISceneCaptureStateActive : UISceneCaptureStateInactive;
}

__attribute__((constructor))
static void installSceneCaptureState(void) {
    class_addMethod(UITraitCollection.class, sel_registerName("sceneCaptureState"),
                    (IMP)sceneCaptureState, "q@:");
}
