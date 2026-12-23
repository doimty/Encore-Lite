// Diagnostic: with `launchctl setenv ENCORE_VIEWDUMP <seconds>`, log every scene, window and view (to depth 24)
// that many seconds after launch. Black or empty screens can then be told apart: no window, no root view
// controller, a hosting view without content, or content that is there but not drawn.
#import <Foundation/Foundation.h>
#import <os/log.h>
#import <objc/message.h>
#import <objc/runtime.h>
#include <stdlib.h>

static void dumpView(id view, int depth) {
    CGRect frame = ((CGRect (*)(id, SEL))objc_msgSend)(view, sel_registerName("frame"));
    BOOL hidden = ((BOOL (*)(id, SEL))objc_msgSend)(view, sel_registerName("isHidden"));
    os_log_error(OS_LOG_DEFAULT, "encore: view %{public}*s%{public}@ (%.0f,%.0f %.0fx%.0f)%{public}s", depth * 2, "",
                 NSStringFromClass([view class]), frame.origin.x, frame.origin.y, frame.size.width, frame.size.height,
                 hidden ? " hidden" : "");
    // A navigation bar draws nothing for an item it never received: list what each bar holds.
    if ([view isKindOfClass:objc_getClass("UINavigationBar")]) {
        id item = [view valueForKey:@"topItem"];
        os_log_error(OS_LOG_DEFAULT, "encore: view %{public}*s  item title=%{public}@ left=%{public}@ right=%{public}@",
                     depth * 2, "", [item valueForKey:@"title"], [[item valueForKey:@"leftBarButtonItems"] description],
                     [[item valueForKey:@"rightBarButtonItems"] description]);
    }
    // Navigation controllers: whether the bar is hidden, and what the visible controller asked the bars to hold.
    id controller = ((id (*)(id, SEL))objc_msgSend)(view, sel_registerName("nextResponder"));
    if ([controller isKindOfClass:objc_getClass("UINavigationController")]) {
        id item = [controller valueForKeyPath:@"topViewController.navigationItem"];
        os_log_error(OS_LOG_DEFAULT, "encore: view %{public}*s  nav barHidden=%{public}@ toolbarHidden=%{public}@ title=%{public}@ "
                     "left=%{public}@ right=%{public}@ leading=%{public}@ trailing=%{public}@ toolbarItems=%{public}@",
                     depth * 2, "", [controller valueForKey:@"navigationBarHidden"], [controller valueForKey:@"toolbarHidden"],
                     [item valueForKey:@"title"], [[item valueForKey:@"leftBarButtonItems"] description],
                     [[item valueForKey:@"rightBarButtonItems"] description], [[item valueForKey:@"leadingItemGroups"] description],
                     [[item valueForKey:@"trailingItemGroups"] description],
                     [[controller valueForKeyPath:@"topViewController.toolbarItems"] description]);
    }
    if (depth >= 24) return;
    for (id child in (NSArray *)[view valueForKey:@"subviews"]) dumpView(child, depth + 1);
}

static void (*originalWillConnect)(id, SEL, id, id, id);

static void tracedWillConnect(id self, SEL command, id scene, id session, id options) {
    id role = [session valueForKey:@"role"], configuration = [session valueForKey:@"configuration"];
    os_log_error(OS_LOG_DEFAULT, "encore: willConnect %{public}@ role=%{public}@ configuration=%{public}@ info=%{public}@",
                 NSStringFromClass([scene class]), role, [configuration valueForKey:@"name"],
                 [[session valueForKey:@"userInfo"] description]);
    originalWillConnect(self, command, scene, session, options);
    os_log_error(OS_LOG_DEFAULT, "encore: willConnect done window=%{public}@",
                 NSStringFromClass([[self valueForKey:@"window"] class]));
}

__attribute__((constructor))
static void installViewDump(void) {
    const char *delay = getenv("ENCORE_VIEWDUMP");
    if (!delay) return;
    Class sceneDelegate = objc_getClass("SwiftUI.AppSceneDelegate");
    Method connect = class_getInstanceMethod(sceneDelegate, sel_registerName("scene:willConnectToSession:options:"));
    os_log_error(OS_LOG_DEFAULT, "encore: scene delegate class %p method %p", (__bridge void *)sceneDelegate, connect);
    if (connect) originalWillConnect = (void (*)(id, SEL, id, id, id))method_setImplementation(connect, (IMP)tracedWillConnect);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(atof(delay) * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        Class application = NSClassFromString(@"UIApplication");
        id app = [application valueForKey:@"sharedApplication"];
        NSSet *scenes = [app valueForKey:@"connectedScenes"];
        os_log_error(OS_LOG_DEFAULT, "encore: viewdump delegate=%{public}@ scenes=%lu",
                     NSStringFromClass([[app valueForKey:@"delegate"] class]), (unsigned long)scenes.count);
        for (id scene in scenes) {
            os_log_error(OS_LOG_DEFAULT, "encore: scene %{public}@ delegate=%{public}@ state=%ld",
                         NSStringFromClass([scene class]), NSStringFromClass([[scene valueForKey:@"delegate"] class]),
                         (long)[[scene valueForKey:@"activationState"] integerValue]);
            id sceneDelegate = [scene valueForKey:@"delegate"];
            if ([sceneDelegate respondsToSelector:sel_registerName("window")]) {
                id window = [sceneDelegate valueForKey:@"window"];
                os_log_error(OS_LOG_DEFAULT, "encore: delegate window=%{public}@ scene=%{public}@ root=%{public}@",
                             NSStringFromClass([window class]), NSStringFromClass([[window valueForKey:@"windowScene"] class]),
                             NSStringFromClass([[window valueForKey:@"rootViewController"] class]));
                if (window) dumpView(window, 1);
            }
            if (![scene respondsToSelector:sel_registerName("windows")]) continue;
            for (id window in (NSArray *)[scene valueForKey:@"windows"]) {
                os_log_error(OS_LOG_DEFAULT, "encore: window %{public}@ root=%{public}@ key=%d",
                             NSStringFromClass([window class]),
                             NSStringFromClass([[window valueForKey:@"rootViewController"] class]),
                             [[window valueForKey:@"isKeyWindow"] boolValue]);
                dumpView(window, 1);
            }
        }
    });
}
