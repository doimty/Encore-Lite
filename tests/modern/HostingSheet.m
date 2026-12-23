// Standalone UIKit fixture. Compile with ARC and blocks for iOS 16.
#import "../../shims/modern/uikit/HostingSheet.m"
#include <assert.h>
@interface TestHostingView : UIView
@end
@implementation TestHostingView
- (UIEdgeInsets)safeAreaInsets { return UIEdgeInsetsMake(0,0,34,0); }
@end
@interface SheetContext : NSObject
@end
@implementation SheetContext
- (CGFloat)maximumDetentValue { return 400; }
- (UITraitCollection *)containerTraitCollection { return UITraitCollection.currentTraitCollection; }
@end
int main(void) {
    @autoreleasepool {
        UIWindow *window = [[UIWindow alloc] initWithFrame:CGRectMake(0,0,375,812)];
        UIViewController *vc = [UIViewController new];
        vc.modalPresentationStyle = UIModalPresentationPageSheet;
        vc.view = [[TestHostingView alloc] initWithFrame:CGRectMake(0,0,375,33)];
        [window addSubview:vc.view];
        UIScrollView *scroll = [[UIScrollView alloc] initWithFrame:CGRectMake(0,0,375,0)];
        [vc.view addSubview:scroll];
        scroll.contentSize = CGSizeMake(375,492);
        UISheetPresentationController *sheet = vc.sheetPresentationController;
        __block CGFloat value = -1;
        UISheetPresentationControllerDetent *first =
            [UISheetPresentationControllerDetent customDetentWithIdentifier:@"test"
                resolver:^CGFloat(id context) { return value; }];
        sheet.detents = @[first, UISheetPresentationControllerDetent.largeDetent];
        vc.preferredContentSize = CGSizeMake(375,33);
        measureSheet(sheet);
        assert(sheet.detents.firstObject == first);
        vc.preferredContentSize = CGSizeMake(375,-1);
        scroll.hidden = YES;
        measureSheet(sheet);
        assert(sheet.detents.firstObject == first);
        scroll.hidden = NO;
        vc.view.frame = CGRectMake(0,0,375,80);
        measureSheet(sheet);
        assert(sheet.detents.firstObject == first);
        vc.view.frame = CGRectMake(0,0,375,33);
        measureSheet(sheet);
        UISheetPresentationControllerDetent *fitted = sheet.detents.firstObject;
        assert(fitted != first && [fitted.identifier isEqual:@"test"]);
        id context = [SheetContext new];
        assert([fitted resolvedValueInContext:context] == 400);
        value = 75;
        assert([fitted resolvedValueInContext:context] == 75);
        measureSheet(sheet);
        assert(sheet.detents.firstObject == fitted);
        // Configure a new sheet while its content is still loading.
        value = -1;
        scroll.contentSize = CGSizeMake(0,0);
        sheet.detents = @[first, UISheetPresentationControllerDetent.largeDetent];
        [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.85]];
        assert(sheet.detents.firstObject == first);
        scroll.contentSize = CGSizeMake(375,260);
        [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.85]];
        fitted = sheet.detents.firstObject;
        assert(fitted != first && [fitted resolvedValueInContext:context] == 260);
        // The pending second check must not resize a replacement detent.
        scroll.contentSize = CGSizeMake(0,0);
        sheet.detents = @[first, UISheetPresentationControllerDetent.largeDetent];
        [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.85]];
        UISheetPresentationControllerDetent *replacement =
            [UISheetPresentationControllerDetent customDetentWithIdentifier:@"replacement"
                resolver:^CGFloat(id context) { return -1; }];
        sheet.detents = @[replacement, UISheetPresentationControllerDetent.largeDetent];
        scroll.contentSize = CGSizeMake(375,310);
        [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.45]];
        assert(sheet.detents.firstObject == replacement);
        [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.4]];
        assert([sheet.detents.firstObject resolvedValueInContext:context] == 310);
        puts("HostingSheet delayed content and replacement OK");
    }
}
