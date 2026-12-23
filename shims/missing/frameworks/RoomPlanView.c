// RoomCaptureView.init(frame:arSession:), initializing entry point. Swift can
// only add an allocating convenience initializer to an existing class, so this
// runs iOS 16's -initWithFrame: (which creates its own AR session) on the
// caller's instance.
#include <CoreFoundation/CoreFoundation.h>
#include <CoreGraphics/CoreGraphics.h>
#include <objc/message.h>
#include <objc/runtime.h>

#define SWIFTCALL __attribute__((swiftcall))
#define SWIFTSELF __attribute__((swift_context))

SWIFTCALL void *encoreRoomCaptureViewInit(double x, double y, double width, double height, void *arSession,
                                          SWIFTSELF void *self)
    __asm__("_$s8RoomPlan0A11CaptureViewC5frame9arSessionACSo6CGRectV_So9ARSessionCtcfc");

SWIFTCALL void *encoreRoomCaptureViewInit(double x, double y, double width, double height, void *arSession,
                                          SWIFTSELF void *self) {
    if (arSession) CFRelease(arSession);   // Swift passes initializer arguments owned
    // The class's own implementation, not a subclass override (super.init).
    Class view = objc_getClass("_TtC8RoomPlan15RoomCaptureView");
    SEL selector = sel_registerName("initWithFrame:");
    void *(*initialize)(void *, SEL, CGRect) = (void *)class_getMethodImplementation(view, selector);
    return initialize(self, selector, CGRectMake(x, y, width, height));
}
