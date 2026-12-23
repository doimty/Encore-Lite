// The Catalyst SDK marks UIUpdateLink unavailable. Declare the iOS selectors
// directly and bind the classes to the test library.
#import <UIKit/UIWindow.h>
#import <UIKit/UIViewController.h>
#import <QuartzCore/CADisplayLink.h>
@interface UIUpdateActionPhase : NSObject
@property(class, readonly) UIUpdateActionPhase *afterUpdateComplete, *beforeCATransactionCommit,
    *afterCATransactionCommit, *beforeCADisplayLinkDispatch, *afterCADisplayLinkDispatch;
@end
@class UIUpdateLink, UIUpdateInfo;
typedef void (^Action)(UIUpdateLink *, UIUpdateInfo *);
@interface UIUpdateLink : NSObject
+ (instancetype)updateLinkForView:(UIView *)view;
+ (instancetype)updateLinkForView:(UIView *)view actionTarget:(id)target selector:(SEL)selector;
@property(nonatomic) CAFrameRateRange preferredFrameRateRange;
- (void)addActionToPhase:(UIUpdateActionPhase *)phase handler:(Action)handler;
- (void)addActionWithHandler:(Action)handler;
@property(nonatomic, getter=isEnabled) BOOL enabled;
@property(nonatomic, readonly) UIUpdateInfo *currentUpdateInfo;
@end
@interface Receiver : NSObject
@property(nonatomic) NSInteger count;
@end
@implementation Receiver
- (void)tick:(UIUpdateLink *)sender info:(UIUpdateInfo *)info {
    if (!info || sender.currentUpdateInfo != info) abort();
    self.count++;
    sender.enabled = NO;
}
@end
int main(void) {
    @autoreleasepool {
        UIWindow *window = [[UIWindow alloc] initWithFrame:CGRectMake(0,0,320,480)];
        window.rootViewController = [UIViewController new];
        window.hidden = NO;
        UIView *view = window.rootViewController.view;
        UIUpdateLink *link = [UIUpdateLink updateLinkForView:view];
        NSMutableString *order = [NSMutableString string];
        __block UIUpdateInfo *first = nil;
        Action (^mark)(NSString *) = ^Action(NSString *name) {
            return ^(UIUpdateLink *sender, UIUpdateInfo *info) {
                if (!first) first = info;
                if (!info || info != first || sender.currentUpdateInfo != info) abort();
                [order appendString:name];
            };
        };
        [link addActionToPhase:UIUpdateActionPhase.afterUpdateComplete handler:mark(@"6")];
        [link addActionToPhase:UIUpdateActionPhase.afterCATransactionCommit handler:mark(@"5")];
        [link addActionToPhase:UIUpdateActionPhase.beforeCATransactionCommit handler:mark(@"4")];
        [link addActionToPhase:UIUpdateActionPhase.afterCADisplayLinkDispatch handler:mark(@"3")];
        [link addActionWithHandler:mark(@"1")];
        [link addActionToPhase:UIUpdateActionPhase.beforeCADisplayLinkDispatch handler:mark(@"2")];
        [link addActionToPhase:UIUpdateActionPhase.afterUpdateComplete handler:^(UIUpdateLink *sender, UIUpdateInfo *info) {
            sender.enabled = NO;
        }];
        link.enabled = YES;
        [[NSRunLoop mainRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.15]];
        printf("UIUpdateLink phases %s\n", order.UTF8String);
        Receiver *receiver = [Receiver new];
        UIUpdateLink *other = [UIUpdateLink updateLinkForView:view actionTarget:receiver selector:@selector(tick:info:)];
        other.preferredFrameRateRange = CAFrameRateRangeMake(24, 60, 30);
        other.enabled = YES;
        [[NSRunLoop mainRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.1]];
        printf("Target calls %ld, preferred %.0f\n", (long)receiver.count, other.preferredFrameRateRange.preferred);
        if (other.preferredFrameRateRange.preferred != 30 || other.enabled || receiver.count != 1) return 2;
        return ![order isEqualToString:@"123456"] || link.currentUpdateInfo || link.enabled;
    }
}
