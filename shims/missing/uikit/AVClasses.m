// AVAudioApplication (AVFAudio, iOS 17) over AVAudioSession, and AVCaptureDeviceRotationCoordinator
// (AVFoundation, iOS 17) over device and interface orientation. AVFoundation classes are reached through the
// runtime so this library does not link it.
#import <UIKit/UIKit.h>
#import <objc/message.h>
#import <objc/runtime.h>

#define RUNTIME(name) __attribute__((objc_runtime_name(#name), visibility("default")))

static id audioSession(void) {
    Class cls = NSClassFromString(@"AVAudioSession");
    return cls ? ((id (*)(id, SEL))objc_msgSend)(cls, sel_registerName("sharedInstance")) : nil;
}

RUNTIME(AVAudioApplication)
@interface EncoreAudioApplication : NSObject {
    BOOL _inputMuted;
    BOOL (^_muteHandler)(BOOL);
}
@end
@implementation EncoreAudioApplication
+ (instancetype)sharedInstance {
    static EncoreAudioApplication *shared;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ shared = [self new]; });
    return shared;
}
// AVAudioApplicationRecordPermission and AVAudioSessionRecordPermission share their values ('undt', 'deny', 'grnt').
- (NSInteger)recordPermission {
    id session = audioSession();
    return session ? ((NSInteger (*)(id, SEL))objc_msgSend)(session, sel_registerName("recordPermission")) : 'deny';
}
+ (void)requestRecordPermissionWithCompletionHandler:(void (^)(BOOL))done {
    id session = audioSession();
    if (session) {
        ((void (*)(id, SEL, id))objc_msgSend)(session, sel_registerName("requestRecordPermission:"), done);
    } else if (done) {
        dispatch_async(dispatch_get_main_queue(), ^{ done(NO); });
    }
}
- (BOOL)isInputMuted {
    @synchronized (self) { return _inputMuted; }
}
// iOS 16 has no process-wide microphone mute: the state is kept and the app's own handler does the muting.
- (BOOL)setInputMuted:(BOOL)muted error:(NSError **)error {
    BOOL (^handler)(BOOL);
    @synchronized (self) {
        if (_inputMuted == muted) return YES;
        handler = _muteHandler;
    }
    if (handler && !handler(muted)) {
        if (error) *error = [NSError errorWithDomain:NSOSStatusErrorDomain code:'!pla' userInfo:nil];
        return NO;
    }
    @synchronized (self) { _inputMuted = muted; }
    [NSNotificationCenter.defaultCenter postNotificationName:@"AVAudioApplicationInputMuteStateChangeNotification"
                                                      object:self
                                                    userInfo:@{@"AVAudioApplicationMuteStateKey": @(muted)}];
    return YES;
}
- (BOOL)setInputMuteStateChangeHandler:(BOOL (^)(BOOL))handler error:(NSError **)error {
    @synchronized (self) { _muteHandler = [handler copy]; }
    return YES;
}
@end

// MARK: - Rotation coordinator

static NSInteger send_integer(id object, const char *name) {
    SEL sel = sel_registerName(name);
    return [object respondsToSelector:sel] ? ((NSInteger (*)(id, SEL))objc_msgSend)(object, sel) : 0;
}

// AVCaptureDevicePosition of the camera feeding a connection (2 = front).
static NSInteger connectionPosition(id connection) {
    SEL ports = sel_registerName("inputPorts");
    if (![connection respondsToSelector:ports]) return 1;
    for (id port in ((NSArray *(*)(id, SEL))objc_msgSend)(connection, ports)) {
        NSInteger position = send_integer(port, "sourceDevicePosition");
        if (position) return position;
    }
    return 1;
}

// AVCaptureVideoOrientation: 1 portrait, 2 upside down, 3 landscape right, 4 landscape left.
static NSInteger videoOrientation(CGFloat angle, BOOL front) {
    switch (((NSInteger)lround(angle / 90.0) % 4 + 4) % 4) {
        case 0: return front ? 4 : 3;
        case 1: return 1;
        case 2: return front ? 3 : 4;
        default: return 2;
    }
}

static const char kRotationAngle = 0;

// -[AVCaptureConnection setVideoRotationAngle:] is what apps do with the coordinator's answer.
static void installConnectionRotation(void) {
    Class cls = NSClassFromString(@"AVCaptureConnection");
    if (!cls) return;
    class_addMethod(cls, sel_registerName("isVideoRotationAngleSupported:"), imp_implementationWithBlock(^BOOL(id self, CGFloat angle) {
        SEL supported = sel_registerName("isVideoOrientationSupported");
        return [self respondsToSelector:supported] && ((BOOL (*)(id, SEL))objc_msgSend)(self, supported) &&
               fmod(angle, 90) == 0;
    }), "B@:d");
    class_addMethod(cls, sel_registerName("setVideoRotationAngle:"), imp_implementationWithBlock(^(id self, CGFloat angle) {
        SEL supported = sel_registerName("isVideoOrientationSupported");
        if (![self respondsToSelector:supported] || !((BOOL (*)(id, SEL))objc_msgSend)(self, supported)) return;
        NSInteger orientation = videoOrientation(angle, connectionPosition(self) == 2);
        ((void (*)(id, SEL, NSInteger))objc_msgSend)(self, sel_registerName("setVideoOrientation:"), orientation);
        objc_setAssociatedObject(self, &kRotationAngle, @(angle), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }), "v@:d");
    class_addMethod(cls, sel_registerName("videoRotationAngle"), imp_implementationWithBlock(^CGFloat(id self) {
        NSNumber *angle = objc_getAssociatedObject(self, &kRotationAngle);
        if (angle) return angle.doubleValue;
        BOOL front = connectionPosition(self) == 2;
        switch (send_integer(self, "videoOrientation")) {
            case 1: return 90;
            case 2: return 270;
            case 3: return front ? 180 : 0;
            case 4: return front ? 0 : 180;
            default: return 0;
        }
    }), "d@:");
}

RUNTIME(AVCaptureDeviceRotationCoordinator)
@interface EncoreRotationCoordinator : NSObject
@property (nonatomic, weak, readonly) id device;
@property (nonatomic, weak, readonly) id previewLayer;
@property (nonatomic, readonly) CGFloat videoRotationAngleForHorizonLevelPreview;
@property (nonatomic, readonly) CGFloat videoRotationAngleForHorizonLevelCapture;
@end
@implementation EncoreRotationCoordinator
// The angle that makes the picture level when "up" is the given orientation (UIDeviceOrientation values).
- (CGFloat)angleFor:(NSInteger)orientation {
    BOOL front = send_integer(self.device, "position") == 2;
    switch (orientation) {
        case UIDeviceOrientationPortraitUpsideDown: return 270;
        case UIDeviceOrientationLandscapeLeft: return front ? 180 : 0;
        case UIDeviceOrientationLandscapeRight: return front ? 0 : 180;
        default: return 90;
    }
}
- (instancetype)initWithDevice:(id)device previewLayer:(id)previewLayer {
    static dispatch_once_t once;
    dispatch_once(&once, ^{ installConnectionRotation(); });
    if ((self = [super init])) {
        _device = device;
        _previewLayer = previewLayer;
        _videoRotationAngleForHorizonLevelPreview = previewLayer ? 90 : 0;
        _videoRotationAngleForHorizonLevelCapture = [self angleFor:UIDeviceOrientationPortrait];
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(orientationChanged:)
                                                   name:UIDeviceOrientationDidChangeNotification object:nil];
        __weak EncoreRotationCoordinator *weak = self;
        dispatch_block_t start = ^{
            [UIDevice.currentDevice beginGeneratingDeviceOrientationNotifications];
            [weak orientationChanged:nil];
        };
        if (NSThread.isMainThread) start(); else dispatch_async(dispatch_get_main_queue(), start);
    }
    return self;
}
- (void)orientationChanged:(NSNotification *)note {
    UIDeviceOrientation device = UIDevice.currentDevice.orientation;
    if (UIDeviceOrientationIsPortrait(device) || UIDeviceOrientationIsLandscape(device)) {
        CGFloat angle = [self angleFor:device];
        if (angle != _videoRotationAngleForHorizonLevelCapture) {
            [self willChangeValueForKey:@"videoRotationAngleForHorizonLevelCapture"];
            _videoRotationAngleForHorizonLevelCapture = angle;
            [self didChangeValueForKey:@"videoRotationAngleForHorizonLevelCapture"];
        }
    }
    if (!self.previewLayer) return;
    // The preview turns with the interface, not the device. UIInterfaceOrientation's landscape values are the
    // device's swapped, so the raw value is the device orientation that shows that interface.
    Class applicationClass = NSClassFromString(@"UIApplication");
    UIApplication *application = [applicationClass valueForKey:@"sharedApplication"];
    for (UIScene *scene in application.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class]) continue;
        CGFloat angle = [self angleFor:(NSInteger)((UIWindowScene *)scene).interfaceOrientation];
        if (angle != _videoRotationAngleForHorizonLevelPreview) {
            [self willChangeValueForKey:@"videoRotationAngleForHorizonLevelPreview"];
            _videoRotationAngleForHorizonLevelPreview = angle;
            [self didChangeValueForKey:@"videoRotationAngleForHorizonLevelPreview"];
        }
        break;
    }
}
+ (BOOL)automaticallyNotifiesObserversForKey:(NSString *)key {
    return ![key hasPrefix:@"videoRotationAngle"] && [super automaticallyNotifiesObserversForKey:key];
}
- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; }
@end
