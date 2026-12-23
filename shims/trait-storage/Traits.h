#import <Foundation/Foundation.h>
NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, UIUserInterfaceSizeClass) {
  UIUserInterfaceSizeClassUnspecified = 0,
  UIUserInterfaceSizeClassCompact = 1,
  UIUserInterfaceSizeClassRegular = 2
};
typedef NS_ENUM(NSInteger, UIUserInterfaceStyle) {
  UIUserInterfaceStyleUnspecified = 0,
  UIUserInterfaceStyleLight = 1,
  UIUserInterfaceStyleDark = 2
};
typedef NS_ENUM(NSInteger, UIUserInterfaceLayoutDirection) {
  UIUserInterfaceLayoutDirectionLeftToRight = 0,
  UIUserInterfaceLayoutDirectionRightToLeft = 1
};
typedef NS_ENUM(NSInteger, UITraitEnvironmentLayoutDirection) {
  UITraitEnvironmentLayoutDirectionUnspecified = -1,
  UITraitEnvironmentLayoutDirectionLeftToRight = 0,
  UITraitEnvironmentLayoutDirectionRightToLeft = 1
};
typedef NS_ENUM(NSInteger, UIDisplayGamut) {
  UIDisplayGamutUnspecified = -1,
  UIDisplayGamutSRGB = 0,
  UIDisplayGamutP3 = 1
};
typedef NS_ENUM(NSInteger, UIAccessibilityContrast) {
  UIAccessibilityContrastUnspecified = -1,
  UIAccessibilityContrastNormal = 0,
  UIAccessibilityContrastHigh = 1
};
typedef NS_ENUM(NSInteger, UILegibilityWeight) {
  UILegibilityWeightUnspecified = -1,
  UILegibilityWeightRegular = 0,
  UILegibilityWeightBold = 1
};
typedef NS_ENUM(NSInteger, UIUserInterfaceLevel) {
  UIUserInterfaceLevelUnspecified = -1,
  UIUserInterfaceLevelBase = 0,
  UIUserInterfaceLevelElevated = 1
};
typedef NS_ENUM(NSInteger, UIUserInterfaceActiveAppearance) {
  UIUserInterfaceActiveAppearanceUnspecified = -1,
  UIUserInterfaceActiveAppearanceInactive = 0,
  UIUserInterfaceActiveAppearanceActive = 1
};
typedef NS_ENUM(NSInteger, UIUserInterfaceIdiom) {
  UIUserInterfaceIdiomUnspecified = -1,
  UIUserInterfaceIdiomPhone = 0,
  UIUserInterfaceIdiomPad = 1,
  UIUserInterfaceIdiomTV = 2,
  UIUserInterfaceIdiomCarPlay = 3,
  UIUserInterfaceIdiomMac = 5,
  UIUserInterfaceIdiomVision = 6
};
typedef NS_ENUM(NSInteger, UIForceTouchCapability) {
  UIForceTouchCapabilityUnknown = 0,
  UIForceTouchCapabilityUnavailable = 1,
  UIForceTouchCapabilityAvailable = 2
};
typedef NS_ENUM(NSInteger, UIImageDynamicRange) {
  UIImageDynamicRangeUnspecified = -1,
  UIImageDynamicRangeStandard = 0,
  UIImageDynamicRangeConstrainedHigh = 1,
  UIImageDynamicRangeHigh = 2
};
typedef NS_ENUM(NSInteger, UINSToolbarItemPresentationSize) {
  UINSToolbarItemPresentationSizeUnspecified = -1,
  UINSToolbarItemPresentationSizeRegular = 0,
  UINSToolbarItemPresentationSizeSmall = 1,
  UINSToolbarItemPresentationSizeLarge = 3
};
typedef NSString * UIContentSizeCategory NS_TYPED_ENUM;
extern UIContentSizeCategory const UIContentSizeCategoryUnspecified;
extern UIContentSizeCategory const UIContentSizeCategoryLarge;

@interface UITraitCollection : NSObject <NSCopying>
@property (nonatomic, readonly) UIUserInterfaceIdiom userInterfaceIdiom;
@property (nonatomic, readonly) UIUserInterfaceStyle userInterfaceStyle;
@property (nonatomic, readonly) UITraitEnvironmentLayoutDirection layoutDirection;
@property (nonatomic, readonly) CGFloat displayScale;
@property (nonatomic, readonly) UIUserInterfaceSizeClass horizontalSizeClass;
@property (nonatomic, readonly) UIUserInterfaceSizeClass verticalSizeClass;
@property (nonatomic, readonly) UIForceTouchCapability forceTouchCapability;
@property (nonatomic, copy, readonly) UIContentSizeCategory preferredContentSizeCategory;
@property (nonatomic, readonly) UIDisplayGamut displayGamut;
@property (nonatomic, readonly) UIAccessibilityContrast accessibilityContrast;
@property (nonatomic, readonly) UIUserInterfaceLevel userInterfaceLevel;
@property (nonatomic, readonly) UILegibilityWeight legibilityWeight;
@property (nonatomic, readonly) UIUserInterfaceActiveAppearance activeAppearance;
@property (nonatomic, readonly, class) UITraitCollection *currentTraitCollection;
+ (instancetype)traitCollectionWithUserInterfaceIdiom:(UIUserInterfaceIdiom)idiom;
+ (instancetype)traitCollectionWithUserInterfaceStyle:(UIUserInterfaceStyle)style;
+ (instancetype)traitCollectionWithLayoutDirection:(UITraitEnvironmentLayoutDirection)direction;
+ (instancetype)traitCollectionWithDisplayScale:(CGFloat)scale;
+ (instancetype)traitCollectionWithHorizontalSizeClass:(UIUserInterfaceSizeClass)size;
+ (instancetype)traitCollectionWithVerticalSizeClass:(UIUserInterfaceSizeClass)size;
+ (instancetype)traitCollectionWithForceTouchCapability:(UIForceTouchCapability)capability;
+ (instancetype)traitCollectionWithPreferredContentSizeCategory:(UIContentSizeCategory)category;
+ (instancetype)traitCollectionWithDisplayGamut:(UIDisplayGamut)gamut;
+ (instancetype)traitCollectionWithAccessibilityContrast:(UIAccessibilityContrast)contrast;
+ (instancetype)traitCollectionWithUserInterfaceLevel:(UIUserInterfaceLevel)level;
+ (instancetype)traitCollectionWithLegibilityWeight:(UILegibilityWeight)weight;
+ (instancetype)traitCollectionWithActiveAppearance:(UIUserInterfaceActiveAppearance)appearance;
+ (instancetype)traitCollectionWithTraitsFromCollections:(NSArray<UITraitCollection *> *)collections;
@end

@interface UIWindowScene : NSObject
@property (nonatomic, readonly) UITraitCollection *traitCollection;
@end
@interface UIView : NSObject
@property (nonatomic, readonly) UITraitCollection *traitCollection;
@end
@interface UIViewController : NSObject
@property (nonatomic, readonly) UITraitCollection *traitCollection;
@end
@interface UIPresentationController : NSObject
@property (nonatomic, readonly) UITraitCollection *traitCollection;
@end
@interface UICellConfigurationState : NSObject
- (instancetype)initWithTraitCollection:(UITraitCollection *)traitCollection;
@end

NS_ASSUME_NONNULL_END

NS_ASSUME_NONNULL_BEGIN
@protocol UITraitEnvironment <NSObject>
@property (nonatomic, readonly) UITraitCollection *traitCollection;
@end
@interface UIView (EncoreEnvironment) <UITraitEnvironment> @end
@interface UIViewController (EncoreEnvironment) <UITraitEnvironment> @end
@interface UIWindowScene (EncoreEnvironment) <UITraitEnvironment> @end
@interface UIPresentationController (EncoreEnvironment) <UITraitEnvironment> @end
NSObject *encoreObserveTraits(id<UITraitEnvironment> owner,
                              void (^handler)(UITraitCollection *, UITraitCollection *));
void encoreStopObservingTraits(NSObject *token);
NS_ASSUME_NONNULL_END
