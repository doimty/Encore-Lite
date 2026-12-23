// Host cluster helper declarations (see UIKitSeam.h): private UIKit 27 ObjC types SwiftUI 27 names in Swift signatures
// (declared here only so Swift can mangle/use them; the iOS 16 runtime has no such symbols except where noted).
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
NS_ASSUME_NONNULL_BEGIN
typedef NS_OPTIONS(NSUInteger, _UILayoutAxes) { _UILayoutAxesNone = 0, _UILayoutAxesHorizontal = 1, _UILayoutAxesVertical = 2 };
typedef struct { CGFloat firstBaselineOffsetFromTop; CGFloat lastBaselineOffsetFromBottom; } _UIBaselineOffsetPair;
@protocol _UIGestureRecognizerContainer <NSObject>
@end
// Exists in iOS 16 UIKitCore (UIView subclass; SwiftUI 27's platform host classes derive from it).
@interface _UIConstraintBasedLayoutHostingView : UIView
@end
// iOS 16 UIKitCore exports this C function without the underscore iOS 27 gives it.
extern double UIAnimationDragCoefficient(void);
// Private in iOS 16 as well: how a view changes the traits its children inherit, and tells them so.
@interface UIView (EncoreChildTraits)
- (UITraitCollection *)_traitCollectionForChildEnvironment:(id)environment;
- (void)_noteTraitsDidChangeRecursively;
- (void)_intrinsicContentSizeInvalidatedForChildView:(UIView *)view;
@end
@interface UITraitCollection (EncoreEnvironmentWrapper)
@property (nonatomic, readonly, nullable) NSObject *_environmentWrapper;
@end
extern BOOL _UIUpdateAdaptiveRateNeeded(void);
NS_ASSUME_NONNULL_END
