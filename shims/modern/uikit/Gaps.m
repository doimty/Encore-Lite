// Overlay gaps slice: hover effect objects.
#import "Gaps.h"

@interface EncoreHoverEffect : NSObject <UIHoverEffect>
@property (nonatomic, readonly) NSInteger kind;
- (instancetype)initWithKind:(NSInteger)kind;
@end

@implementation EncoreHoverEffect
- (instancetype)initWithKind:(NSInteger)kind {
    if ((self = [super init])) _kind = kind;
    return self;
}
- (id)copyWithZone:(NSZone *)zone { return self; }
- (BOOL)isEqual:(id)other {
    return [other isKindOfClass:[EncoreHoverEffect class]] && ((EncoreHoverEffect *)other).kind == _kind;
}
- (NSUInteger)hash { return (NSUInteger)_kind; }
@end

id<UIHoverEffect> EncoreMakeHoverEffect(NSInteger kind) {
    return [[EncoreHoverEffect alloc] initWithKind:kind];
}

@implementation UIHoverStyle (EncoreGaps)
- (instancetype)initWithEncoreEffect:(id<UIHoverEffect>)effect {
    return [UIHoverStyle styleWithEffect:effect shape:nil];
}
@end

// iOS 17: the magnifier an app can show for its own text selection. None here; callers handle a nil session.
#pragma clang diagnostic ignored "-Wunguarded-availability-new"
@implementation UITextLoupeSession
+ (instancetype)beginLoupeSessionAtPoint:(CGPoint)point fromSelectionWidgetView:(UIView *)widget inView:(UIView *)view { return nil; }
- (void)moveToPoint:(CGPoint)point withCaretRect:(CGRect)caret trackingCaret:(BOOL)tracking {}
- (void)invalidate {}
@end
