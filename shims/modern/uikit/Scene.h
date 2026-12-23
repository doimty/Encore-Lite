// Scene cluster helper declarations (see UIKitSeam.h)
//
// The public classes of this slice (UITab, UIDocumentViewController, ...) are declared by the SDK headers and
// implemented in Scene_Classes.m. The private UIKitCore 27 classes below have no SDK header; they are declared
// here so that Swift in module UIKit (other slices too) can name them, and are implemented in Scene_PrivateClasses.m.
// Do not redeclare them in another slice's header.
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

// Hit testing with a touch radius (UIKitCore 27: point/radius/event).
@interface _UIHitTestContext : NSObject
@property (nonatomic, readonly) CGPoint point;
@property (nonatomic, readonly) double radius;
@property (nonatomic, readonly, nullable) UIEvent *event;
+ (instancetype)contextWithPoint:(CGPoint)point radius:(double)radius event:(nullable UIEvent *)event;
+ (instancetype)contextWithPoint:(CGPoint)point radius:(double)radius;
- (instancetype)initWithPoint:(CGPoint)point radius:(double)radius event:(nullable UIEvent *)event;
@end

// Scroll pockets (iOS 26 scroll edge effects). Stand-ins that attach as plain interactions and render nothing.
@interface _UIScrollPocketCollectorInteraction : NSObject <UIInteraction>
@property (nonatomic, copy, nullable, setter=_setName:) NSString *_name;
- (instancetype)init;
@end

@interface _UIScrollPocketContainerInteraction : NSObject <UIInteraction>
@property (nonatomic, weak, nullable, setter=_setScrollView:) UIScrollView *_scrollView;
@property (nonatomic, weak, nullable, setter=_setCollectorInteraction:) _UIScrollPocketCollectorInteraction *_collectorInteraction;
@property (nonatomic, setter=_setEdge:) NSUInteger _edge;
@property (nonatomic, setter=_setElementInteractionRect:) CGRect _elementInteractionRect;
@property (nonatomic, setter=_setActive:, getter=_isActive) BOOL _active;
@property (nonatomic, setter=_setFindsParentScrollView:) BOOL _findsParentScrollView;
- (instancetype)init;
- (instancetype)initWithEdge:(NSUInteger)edge;
- (instancetype)initWithScrollView:(nullable UIScrollView *)scrollView edge:(NSUInteger)edge;
@end

@interface _UIScrollPocketInteraction : NSObject <UIInteraction>
@property (nonatomic, weak, nullable, setter=_setScrollView:) UIScrollView *_scrollView;
@property (nonatomic, weak, nullable, setter=_setCollectorInteraction:) _UIScrollPocketCollectorInteraction *_collectorInteraction;
@property (nonatomic, setter=_setEdge:) NSUInteger _edge;
@property (nonatomic, setter=_setStyle:) NSInteger _style;
@property (nonatomic, setter=_setRequiresPocket:) BOOL _requiresPocket;
@property (nonatomic, setter=_setRect:) CGRect _rect;
@property (nonatomic, setter=_setInsets:) UIEdgeInsets _insets;
@property (nonatomic, retain, nullable, setter=_setCornerRadii:) NSValue *_cornerRadii;
- (instancetype)init;
- (instancetype)initWithStyle:(NSInteger)style;
- (instancetype)initWithScrollView:(nullable UIScrollView *)scrollView edge:(NSUInteger)edge style:(NSInteger)style;
@end

// Hardware button configuration (camera shutter, volume): nothing to configure on iOS 16.
@interface _UIPhysicalButtonConfiguration : NSObject <NSCopying>
@property (nonatomic, setter=_setButton:) NSUInteger _button;
@property (nonatomic, setter=_setBehavior:) NSUInteger _behavior;
@property (nonatomic, copy, nullable, setter=_setBehaviorOptions:) id _behaviorOptions;
@property (nonatomic, copy, nullable, setter=_setName:) NSString *_name;
@property (nonatomic, setter=_setWantsSystemShellExclusivePriority:) BOOL _wantsSystemShellExclusivePriority;
+ (instancetype)_configurationWithPhysicalButton:(NSUInteger)button behavior:(NSUInteger)behavior behaviorOptions:(nullable id)options;
+ (NSArray *)_cameraShutterConfigurations;
+ (NSArray *)_cameraShutterConfigurationsWithOptions:(nullable id)options;
+ (NSArray *)_cameraShutterConfigurationsWithOptionsProvider:(nullable id)provider;
+ (NSArray *)_cameraShutterConfigurationsWithFilter:(nullable id)filter andOptionsProvider:(nullable id)provider;
+ (NSArray *)_volumeConfigurations;
+ (NSArray *)_volumeCameraShutterConfigurationsWithOptionsProvider:(nullable id)provider;
+ (instancetype)_cameraCaptureShutterConfigurationWithOptionsProvider:(nullable id)provider;
+ (instancetype)_ringerButtonDynamicActionConfiguration;
@end

@interface _UIPhysicalButtonInteraction : NSObject <UIInteraction>
@property (nonatomic, copy, setter=_setConfigurations:) NSSet *_configurations;
@property (nonatomic, weak, nullable, readonly) id _delegate;
@property (nonatomic, setter=_setEnabled:, getter=_isEnabled) BOOL _enabled;
@property (nonatomic, copy, nullable, setter=_setName:) NSString *_name;
@property (nonatomic, setter=_setIdentifier:) NSUInteger _identifier;
@property (nonatomic, setter=_setWantsRelaxedVisibilityRequirement:) BOOL _wantsRelaxedVisibilityRequirement;
@property (nonatomic, setter=_setWantsSystemShellExclusivePriority:) BOOL _wantsSystemShellExclusivePriority;
- (instancetype)init;
- (instancetype)initWithConfigurations:(nullable id)configurations delegate:(nullable id)delegate;
@end

// A search-suggestion section: header title/action plus the items below it.
@interface _UISearchSuggestionItemGroup : NSObject
@property (nonatomic, readonly, copy, nullable) NSString *headerTitle;
@property (nonatomic, readonly, nullable) UIAction *headerAction;
@property (nonatomic, readonly, copy) NSArray *suggestionItems;
- (instancetype)initWithHeaderTitle:(nullable NSString *)title headerAction:(nullable UIAction *)action suggestionItems:(NSArray *)items;
- (instancetype)initWithHeaderTitle:(nullable NSString *)title suggestionItems:(NSArray *)items;
@end

// Mirrors the properties of one navigation item onto another.
@interface _UINavigationItemProxy : NSObject
+ (void)transferPropertiesFromItem:(UINavigationItem *)source toDestinationItem:(UINavigationItem *)destination;
- (instancetype)initWithDestinationNavigationItem:(UINavigationItem *)destination sourceNavigationItem:(UINavigationItem *)source;
- (void)reloadDestinationItemFromSource;
@end

@interface _UIDragSessionProperties : NSObject
@property (nonatomic) BOOL _supportsSystemDrag;
@property (nonatomic) BOOL _rotatable;
@property (nonatomic) BOOL _resizable;
@property (nonatomic) BOOL _wantsElasticEffects;
@property (nonatomic) BOOL _confineToLocalDevice;
@property (nonatomic) BOOL _avoidsKeyboardSuppression;
@property (nonatomic) CGSize _minimumResizableSize;
@property (nonatomic) CGSize _maximumResizableSize;
@end

// Multi-tap recognizer used by text interaction. iOS 16 has the same class under this name in UIKitCore but
// does not export it, so the seam's copy is a UIGestureRecognizer subclass registered under another runtime name
// whose methods are copied from the real class at load time (see Scene_PrivateClasses.m).
__attribute__((objc_runtime_name("EncoreUITextMultiTapRecognizer")))
@interface UITextMultiTapRecognizer : UIGestureRecognizer
@property (nonatomic, readonly) NSUInteger tapCount;
@property (nonatomic) NSUInteger numberOfTouchesRequired;
@property (nonatomic) NSUInteger minimumNumberOfTapsRequired;
@property (nonatomic) double maximumTouchDownDuration;
@property (nonatomic) double maximumIntervalBetweenTaps;
@property (nonatomic) double allowableMovement;
@property (nonatomic) BOOL recognizesOnSubsequentTouchDowns;
@property (nonatomic) NSInteger requiredButtonMask;
@property (nonatomic, readonly, nullable) NSArray *touchesForTap;
@property (nonatomic, readonly) CGPoint location;
- (instancetype)initWithTarget:(nullable id)target tapAction:(SEL)action;
@end

NS_ASSUME_NONNULL_END
