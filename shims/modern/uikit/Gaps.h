// Overlay gaps slice (docs/modern/overlay-gaps.md): ObjC helpers for Gaps_*.swift.
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

// A hover effect object for the Swift effect structs (UIHoverLiftEffect, ...). `kind`: 0 resolved, 1 highlight, 2 lift,
// 3 automatic. There is no hover rendering on iOS 16: the object only identifies the effect.
UIKIT_EXTERN id<UIHoverEffect> EncoreMakeHoverEffect(NSInteger kind);

@interface UIHoverStyle (EncoreGaps)
// Designated entry for the Swift `init(effect:shape:)`; returns the style created by +styleWithEffect:shape:.
- (instancetype)initWithEncoreEffect:(id<UIHoverEffect>)effect NS_SWIFT_NAME(init(encoreEffect:));
@end

NS_ASSUME_NONNULL_END
