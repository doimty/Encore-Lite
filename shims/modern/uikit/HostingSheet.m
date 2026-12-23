// A hosted scroll view can report UIViewNoIntrinsicMetric as the sheet's
// preferred height. A custom detent reading it leaves only the home indicator.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>

static char fittedKey;

static CGFloat hostedHeight(UIView *view) {
    if (view.hidden) return 0;
    if ([view isKindOfClass:UIScrollView.class]) {
        UIScrollView *scroll = (id)view;
        if (scroll.bounds.size.height <= scroll.safeAreaInsets.bottom + 1)
            return scroll.contentSize.height;
        return 0;
    }
    CGFloat height = 0;
    for (UIView *child in view.subviews)
        height = fmax(height, hostedHeight(child));
    return height;
}

// Return YES only when a later layout could make this configuration usable.
static BOOL measureSheet(UISheetPresentationController *sheet) {
    UIViewController *vc = sheet.presentedViewController;
    UIView *view = vc.viewIfLoaded;
    if (!vc || vc.isBeingDismissed || sheet.selectedDetentIdentifier) return NO;
    if (!view.window || vc.isBeingPresented) return YES;
    if (vc.preferredContentSize.height != UIViewNoIntrinsicMetric ||
        view.bounds.size.height > view.safeAreaInsets.bottom + 1 ||
        ![NSStringFromClass(view.class) containsString:@"HostingView"]) return NO;
    NSArray *items = sheet.detents;
    if (items.count != 2 || objc_getAssociatedObject(items.firstObject, &fittedKey) ||
        ![[items.lastObject identifier] isEqual:UISheetPresentationControllerDetentIdentifierLarge] ||
        [[items.firstObject identifier] isEqual:UISheetPresentationControllerDetentIdentifierMedium]) return NO;
    CGFloat height = hostedHeight(view);
    if (!isfinite(height) || height <= view.bounds.size.height) return YES;
    UISheetPresentationControllerDetent *first = items.firstObject;
    UISheetPresentationControllerDetent *fitted =
        [UISheetPresentationControllerDetent customDetentWithIdentifier:first.identifier
            resolver:^CGFloat(id<UISheetPresentationControllerDetentResolutionContext> context) {
                CGFloat value = [first resolvedValueInContext:context];
                return value > 0 ? value : fmin(height, context.maximumDetentValue);
            }];
    objc_setAssociatedObject(fitted, &fittedKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    sheet.detents = @[fitted, items.lastObject];
    [sheet invalidateDetents];
    return NO;
}

static void scheduleMeasurement(UISheetPresentationController *sheet, unsigned attempt) {
    __weak UISheetPresentationController *weakSheet = sheet;
    __weak id expected = sheet.detents.firstObject;
    __weak id large = sheet.detents.lastObject;
    // Check at 0.6, 1.2 and 2.4 seconds. Never retain a dismissed controller.
    int64_t delay = (attempt == 2 ? 1200 : 600) * NSEC_PER_MSEC;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, delay), dispatch_get_main_queue(), ^{
        UISheetPresentationController *current = weakSheet;
        NSArray *items = current.detents;
        if (items.count != 2 || items.firstObject != expected || items.lastObject != large) return;
        if (measureSheet(current) && attempt < 2) scheduleMeasurement(current, attempt + 1);
    });
}

@implementation UISheetPresentationController (EncoreHostingSheet)
+ (void)load {
    Method method = class_getInstanceMethod(self, @selector(setDetents:));
    if (!method) return;
    void (*original)(id, SEL, NSArray *) = (void *)method_getImplementation(method);
    method_setImplementation(method, imp_implementationWithBlock(^(UISheetPresentationController *sheet, NSArray *items) {
        original(sheet, @selector(setDetents:), items);
        if (items.count != 2 || objc_getAssociatedObject(items.firstObject, &fittedKey)) return;
        if (![[items.lastObject identifier] isEqual:UISheetPresentationControllerDetentIdentifierLarge] ||
            [[items.firstObject identifier] isEqual:UISheetPresentationControllerDetentIdentifierMedium]) return;
        scheduleMeasurement(sheet, 0);
    }));
}
@end
