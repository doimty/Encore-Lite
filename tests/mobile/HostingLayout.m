#import <UIKit/UIKit.h>
#include <stdio.h>
extern void encoreTrackHostingLayout(UIView *);

@interface SampleHostingView : UIView
@property(nonatomic) NSUInteger requests;
@property(nonatomic) NSUInteger layouts;
@end
@implementation SampleHostingView
- (void)setNeedsLayout { self.requests++; }
- (void)layoutSubviews { self.layouts++; [self setNeedsLayout]; }
@end
@interface ChildHostingView : SampleHostingView
@end
@implementation ChildHostingView
@end
@interface EmbeddedView : SampleHostingView
@end
@implementation EmbeddedView
@end

static void drain(void) {
    [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
}

int main(void) {
    @autoreleasepool {
        CGRect frame = CGRectMake(0, 0, 320, 480);
        SampleHostingView *a = [[SampleHostingView alloc] initWithFrame:frame];
        SampleHostingView *b = [[SampleHostingView alloc] initWithFrame:frame];
        ChildHostingView *c = [[ChildHostingView alloc] initWithFrame:frame];
        encoreTrackHostingLayout(a);
        encoreTrackHostingLayout(a);
        encoreTrackHostingLayout(c);
        UIWindow *window = [[UIWindow alloc] initWithFrame:frame];
        UIViewController *owner = [UIViewController new];
        window.rootViewController = owner;
        window.hidden = NO;
        [owner.view addSubview:a];
        encoreTrackHostingLayout(a);
        EmbeddedView *small = [[EmbeddedView alloc] initWithFrame:CGRectMake(0,0,44,44)];
        [owner.view addSubview:small];
        EmbeddedView *child = [[EmbeddedView alloc] initWithFrame:frame];
        [owner.view addSubview:child];
        drain();
        a.requests = b.requests = c.requests = child.requests = 0;
        child.layouts = small.layouts = 0;
        for (int i = 0; i < 100; i++) {
            [a layoutSubviews];
            [b layoutSubviews];
            [c layoutSubviews];
            [child layoutSubviews];
            [small layoutSubviews];
        }
        if (small.layouts != 100) return 8;
        if (child.layouts != 4 || child.requests != 3 || b.layouts != 100) return 5;
        printf("Before draining %lu %lu %lu\n", a.requests, b.requests, c.requests);
        if (a.requests != 3 || b.requests != 100 || c.requests != 3) return 1;
        drain();
        if (child.requests != 4) return 6;
        [child layoutSubviews];
        if (child.layouts != 5) return 7;
        window.hidden = YES;
        if (a.requests != 4 || b.requests != 100 || c.requests != 4) return 2;
        for (int i = 0; i < 5; i++) [a layoutSubviews];
        a.bounds = CGRectMake(0, 0, 480, 320);
        NSUInteger before = a.requests;
        [a setNeedsLayout];
        if (a.requests != before + 1) return 3;
        __weak SampleHostingView *weakHost;
        @autoreleasepool {
            SampleHostingView *temp = [[SampleHostingView alloc] initWithFrame:frame];
            weakHost = temp;
            encoreTrackHostingLayout(temp);
            for (int i = 0; i < 5; i++) [temp layoutSubviews];
        }
        if (weakHost) return 4;
        drain();
        puts("Hosting layout passed coalescing, isolation, resize and release");
    }
    return 0;
}
