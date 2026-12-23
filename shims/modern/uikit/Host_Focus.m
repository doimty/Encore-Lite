// _UIFocusScrollBoundaryMetrics: value object UIKit 27 hands to focus-scroll code (SwiftUI only names the class).
#import <UIKit/UIKit.h>
@interface _UIFocusScrollBoundaryMetrics : NSObject
@property (nonatomic, readonly) id<UIFocusItem> focusItem;
@property (nonatomic, readonly) id<UIFocusEnvironment> owningEnvironment;
@property (nonatomic, readonly) BOOL shouldSearchX;
@property (nonatomic, readonly) BOOL shouldSearchY;
@property (nonatomic, readonly) CGRect localFocusedRect;
@property (nonatomic, readonly) CGPoint localFocusedCenter;
@property (nonatomic, readonly) CGPoint minContentOffset;
@property (nonatomic, readonly) CGPoint maxContentOffset;
@property (nonatomic) BOOL isMinX;
@property (nonatomic) BOOL isMaxX;
@property (nonatomic) BOOL isMinY;
@property (nonatomic) BOOL isMaxY;
@end
@implementation _UIFocusScrollBoundaryMetrics
@end
