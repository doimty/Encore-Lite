// Use UIKit's C entry point. The modern Swift UIApplicationMain overlay
// is not exported from UIKit.framework on iOS 16. Keep the launch delegate
// in Objective-C and let the Swift controller exercise the newer UIKit APIs.
#import <UIKit/UIKit.h>

@interface EncoreNotesDelegate : UIResponder <UIApplicationDelegate>
@property(nonatomic, strong) UIWindow *window;
@end

@implementation EncoreNotesDelegate
- (BOOL)application:(UIApplication *)app didFinishLaunchingWithOptions:(NSDictionary *)options {
    self.window = [[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
    self.window.rootViewController = [NSClassFromString(@"EncoreNotesController") new];
    [self.window makeKeyAndVisible];
    return YES;
}
@end

int main(int argc, char **argv) {
    @autoreleasepool { return UIApplicationMain(argc, argv, nil, NSStringFromClass(EncoreNotesDelegate.class)); }
}
