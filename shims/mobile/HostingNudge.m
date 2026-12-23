// Make an invalidated SwiftUI graph actually update.
//
// An Observation change invalidates the attribute that read the value
// (Graph.c), but on iOS 16 nothing schedules the update cycle that re-runs
// the body: it happens only when some other change or layout pass comes along. An app that
// finishes loading and flips an @Observable flag then stays on its previous
// screen until the next unrelated event.
//
// iOS 16's hosting view evaluates the invalidated graph in layoutSubviews, so
// ask every hosting view for a layout pass. Calls are coalesced to one per run
// loop turn, repeated a few times because the first update can be swallowed.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <string.h>

// A window can become visible before its scene is listed in connectedScenes.
// Track these weakly so a detached host never keeps its controller alive.
static NSHashTable<UIWindow *> *visibleWindows;
__attribute__((constructor)) static void observeWindows(void) {
    [NSNotificationCenter.defaultCenter addObserverForName:UIWindowDidBecomeVisibleNotification
        object:nil queue:nil usingBlock:^(NSNotification *note) {
            if (![NSThread isMainThread] || ![note.object isKindOfClass:UIWindow.class]) return;
            if (!visibleWindows) visibleWindows = NSHashTable.weakObjectsHashTable;
            [visibleWindows addObject:note.object];
        }];
}

static void markHostingViews(UIView *view, int depth) {
    if (depth > 64) return;
    const char *name = object_getClassName(view);
    if (strstr(name, "HostingView")) {
        [view setNeedsLayout];
    }
    for (UIView *child in view.subviews) markHostingViews(child, depth + 1);
}

static void nudgeAll(void) {
    NSMutableSet<UIWindow *> *windows = [NSMutableSet set];
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if ([scene isKindOfClass:UIWindowScene.class])
            [windows addObjectsFromArray:((UIWindowScene *)scene).windows];
    }
    if (visibleWindows) [windows addObjectsFromArray:visibleWindows.allObjects];
    for (UIWindow *window in windows) {
        if (!window.isHidden) markHostingViews(window, 0);
    }
}

// The graph bridge calls this on the main thread. Keep at most one pending
// traversal per delay, even if many readers change on successive run loops.
// A new change still gets a prompt pass while older retries are outstanding.
static void schedulePass(unsigned slot, int milliseconds) {
    static unsigned pending;
    unsigned bit = 1u << slot;
    if (pending & bit) return;
    pending |= bit;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, milliseconds * NSEC_PER_MSEC),
                   dispatch_get_main_queue(), ^{
        pending &= ~bit;
        nudgeAll();
    });
}

void encoreNudgeHostingViews(void) {
    static const int delays[] = {0, 80, 160, 320, 640};
    for (unsigned slot = 0; slot < sizeof(delays) / sizeof(delays[0]); ++slot)
        schedulePass(slot, delays[slot]);
}
