// PHPickerViewController members that newer SDKs import from libswiftPhotosUI and iOS 16 lacks. The Swift
// PhotosUI types in this library (EncorePhotosUI) are separate from the iOS 16 Objective-C configuration, so:
//  * init(configuration:) builds a real picker, carrying over the selection limit;
//  * the delegate setter installs an adapter that forwards picker:didFinishPicking: when the app's delegate
//    implements it in Objective-C, and otherwise just dismisses the picker (a documented limitation: a
//    Swift-only conformance does not receive results).
#import <Photos/Photos.h>
#import <PhotosUI/PhotosUI.h>
#import <UIKit/UIKit.h>
#import <objc/message.h>
#import <objc/runtime.h>

extern __attribute__((swiftcall)) long
encorePickerSelectionLimit(__attribute__((swift_context)) const void *configuration)
    __asm__("_$s14EncorePhotosUI21PHPickerConfigurationV14selectionLimitSivg");

@interface EncorePickerDelegate : NSObject <PHPickerViewControllerDelegate>
@property (nonatomic, weak) id target;
@end

@implementation EncorePickerDelegate
- (void)picker:(PHPickerViewController *)picker didFinishPicking:(NSArray<PHPickerResult *> *)results {
    id target = self.target;
    if ([target respondsToSelector:@selector(picker:didFinishPicking:)]) {
        ((void (*)(id, SEL, id, id))objc_msgSend)(target, @selector(picker:didFinishPicking:), picker, results);
    } else {
        [picker dismissViewControllerAnimated:YES completion:nil];
    }
}
@end

__attribute__((swiftcall, visibility("default"))) void *
encorePickerInit(const void *configuration)
    __asm__("_$sSo22PHPickerViewControllerC8PhotosUIE13configurationAbC0A13ConfigurationV_tcfC");

__attribute__((swiftcall)) void *encorePickerInit(const void *configuration) {
    PHPickerConfiguration *native = [[PHPickerConfiguration alloc] init];
    native.selectionLimit = encorePickerSelectionLimit(configuration);
    return (__bridge_retained void *)[[PHPickerViewController alloc] initWithConfiguration:native];
}

__attribute__((swiftcall, visibility("default"))) void
encorePickerSetDelegate(void *delegate, const void *witness, __attribute__((swift_context)) void *picker)
    __asm__("_$sSo22PHPickerViewControllerC8PhotosUIE8delegateAC0abC8Delegate_pSgvs");

__attribute__((swiftcall)) void encorePickerSetDelegate(void *delegate, const void *witness,
                                                        __attribute__((swift_context)) void *picker) {
    static const char key;
    PHPickerViewController *controller = (__bridge PHPickerViewController *)picker;
    EncorePickerDelegate *adapter = [EncorePickerDelegate new];
    adapter.target = (__bridge id)delegate;
    objc_setAssociatedObject(controller, &key, adapter, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    controller.delegate = delegate ? adapter : nil;
}
