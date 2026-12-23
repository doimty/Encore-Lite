// Private UIKitCore 27 classes SwiftUI 27 instantiates that iOS 16 does not have (declared in Scene.h).
// Where the class carries state SwiftUI reads back, it keeps it; interactions attach to views and do nothing else.
#import "Scene.h"
#import <objc/runtime.h>

#pragma clang diagnostic ignored "-Wincomplete-implementation"

// UIInteraction plumbing shared by the interaction stand-ins.
#define ENCORE_INTERACTION_BODY \
    - (UIView *)view { return _view; } \
    - (void)willMoveToView:(UIView *)view {} \
    - (void)didMoveToView:(UIView *)view { _view = view; }

// MARK: - _UIHitTestContext

@implementation _UIHitTestContext {
    CGPoint _point;
    double _radius;
    UIEvent *_event;
}
@synthesize point = _point, radius = _radius, event = _event;

+ (instancetype)contextWithPoint:(CGPoint)point radius:(double)radius event:(UIEvent *)event {
    return [[self alloc] initWithPoint:point radius:radius event:event];
}

+ (instancetype)contextWithPoint:(CGPoint)point radius:(double)radius {
    return [[self alloc] initWithPoint:point radius:radius event:nil];
}

- (instancetype)initWithPoint:(CGPoint)point radius:(double)radius event:(UIEvent *)event {
    if ((self = [super init])) {
        _point = point;
        _radius = radius;
        _event = event;
    }
    return self;
}
@end

// MARK: - Scroll pockets

@implementation _UIScrollPocketCollectorInteraction {
    __weak UIView *_view;
}
@synthesize _name = __name;
- (instancetype)init { return [super init]; }
ENCORE_INTERACTION_BODY
@end

@implementation _UIScrollPocketContainerInteraction {
    __weak UIView *_view;
}
@synthesize _scrollView = __scrollView, _collectorInteraction = __collectorInteraction, _edge = __edge;
@synthesize _elementInteractionRect = __elementInteractionRect, _active = __active, _findsParentScrollView = __findsParentScrollView;

- (instancetype)init { return [super init]; }

- (instancetype)initWithEdge:(NSUInteger)edge {
    if ((self = [super init])) __edge = edge;
    return self;
}

- (instancetype)initWithScrollView:(UIScrollView *)scrollView edge:(NSUInteger)edge {
    if ((self = [super init])) {
        __scrollView = scrollView;
        __edge = edge;
    }
    return self;
}
ENCORE_INTERACTION_BODY
@end

@implementation _UIScrollPocketInteraction {
    __weak UIView *_view;
}
@synthesize _scrollView = __scrollView, _collectorInteraction = __collectorInteraction, _edge = __edge, _style = __style;
@synthesize _requiresPocket = __requiresPocket, _rect = __rect, _insets = __insets, _cornerRadii = __cornerRadii;

- (instancetype)init { return [super init]; }

- (instancetype)initWithStyle:(NSInteger)style {
    if ((self = [super init])) __style = style;
    return self;
}

- (instancetype)initWithScrollView:(UIScrollView *)scrollView edge:(NSUInteger)edge style:(NSInteger)style {
    if ((self = [super init])) {
        __scrollView = scrollView;
        __edge = edge;
        __style = style;
    }
    return self;
}
ENCORE_INTERACTION_BODY
@end

// MARK: - Physical buttons

@implementation _UIPhysicalButtonConfiguration
@synthesize _button = __button, _behavior = __behavior, _behaviorOptions = __behaviorOptions, _name = __name;
@synthesize _wantsSystemShellExclusivePriority = __wantsSystemShellExclusivePriority;

+ (instancetype)_configurationWithPhysicalButton:(NSUInteger)button behavior:(NSUInteger)behavior behaviorOptions:(id)options {
    _UIPhysicalButtonConfiguration *configuration = [[self alloc] init];
    configuration->__button = button;
    configuration->__behavior = behavior;
    configuration->__behaviorOptions = [options copy];
    return configuration;
}

// iOS 16 has no camera-shutter or volume button routing: apps get no configurations to register.
+ (NSArray *)_cameraShutterConfigurations { return @[]; }
+ (NSArray *)_cameraShutterConfigurationsWithOptions:(id)options { return @[]; }
+ (NSArray *)_cameraShutterConfigurationsWithOptionsProvider:(id)provider { return @[]; }
+ (NSArray *)_cameraShutterConfigurationsWithFilter:(id)filter andOptionsProvider:(id)provider { return @[]; }
+ (NSArray *)_volumeConfigurations { return @[]; }
+ (NSArray *)_volumeCameraShutterConfigurationsWithOptionsProvider:(id)provider { return @[]; }

+ (instancetype)_cameraCaptureShutterConfigurationWithOptionsProvider:(id)provider {
    return [self _configurationWithPhysicalButton:0 behavior:0 behaviorOptions:nil];
}

+ (instancetype)_ringerButtonDynamicActionConfiguration {
    return [self _configurationWithPhysicalButton:0 behavior:0 behaviorOptions:nil];
}

- (id)copyWithZone:(NSZone *)zone {
    _UIPhysicalButtonConfiguration *copy = [[[self class] allocWithZone:zone] init];
    copy->__button = __button;
    copy->__behavior = __behavior;
    copy->__behaviorOptions = [__behaviorOptions copy];
    copy->__name = [__name copy];
    copy->__wantsSystemShellExclusivePriority = __wantsSystemShellExclusivePriority;
    return copy;
}
@end

@implementation _UIPhysicalButtonInteraction {
    __weak UIView *_view;
}
@synthesize _configurations = __configurations, _delegate = __delegate, _enabled = __enabled, _name = __name;
@synthesize _identifier = __identifier, _wantsRelaxedVisibilityRequirement = __wantsRelaxedVisibilityRequirement;
@synthesize _wantsSystemShellExclusivePriority = __wantsSystemShellExclusivePriority;

- (instancetype)init { return [self initWithConfigurations:nil delegate:nil]; }

- (instancetype)initWithConfigurations:(id)configurations delegate:(id)delegate {
    if ((self = [super init])) {
        __configurations = [configurations isKindOfClass:[NSSet class]] ? [configurations copy]
            : [NSSet setWithArray:[configurations isKindOfClass:[NSArray class]] ? configurations : @[]];
        __delegate = delegate;
        __enabled = YES;
    }
    return self;
}
ENCORE_INTERACTION_BODY
@end

// MARK: - Search suggestions

@implementation _UISearchSuggestionItemGroup
@synthesize headerTitle = _headerTitle, headerAction = _headerAction, suggestionItems = _suggestionItems;

- (instancetype)initWithHeaderTitle:(NSString *)title headerAction:(UIAction *)action suggestionItems:(NSArray *)items {
    if ((self = [super init])) {
        _headerTitle = [title copy];
        _headerAction = action;
        _suggestionItems = [items copy] ?: @[];
    }
    return self;
}

- (instancetype)initWithHeaderTitle:(NSString *)title suggestionItems:(NSArray *)items {
    return [self initWithHeaderTitle:title headerAction:nil suggestionItems:items];
}
@end

// MARK: - Navigation item proxy

@implementation _UINavigationItemProxy {
    UINavigationItem *_destinationNavigationItem;
    UINavigationItem *_sourceNavigationItem;
}

+ (void)transferPropertiesFromItem:(UINavigationItem *)source toDestinationItem:(UINavigationItem *)destination {
    if (!source || !destination || source == destination) return;
    destination.title = source.title;
    destination.titleView = source.titleView;
    destination.prompt = source.prompt;
    destination.backBarButtonItem = source.backBarButtonItem;
    destination.hidesBackButton = source.hidesBackButton;
    destination.leftItemsSupplementBackButton = source.leftItemsSupplementBackButton;
    destination.leftBarButtonItems = source.leftBarButtonItems;
    destination.rightBarButtonItems = source.rightBarButtonItems;
    destination.largeTitleDisplayMode = source.largeTitleDisplayMode;
    destination.searchController = source.searchController;
    destination.hidesSearchBarWhenScrolling = source.hidesSearchBarWhenScrolling;
    destination.standardAppearance = source.standardAppearance;
    destination.compactAppearance = source.compactAppearance;
    destination.scrollEdgeAppearance = source.scrollEdgeAppearance;
    destination.compactScrollEdgeAppearance = source.compactScrollEdgeAppearance;
    destination.backButtonTitle = source.backButtonTitle;
    destination.backButtonDisplayMode = source.backButtonDisplayMode;
    destination.backAction = source.backAction;
    destination.titleMenuProvider = source.titleMenuProvider;
    destination.style = source.style;
}

- (instancetype)initWithDestinationNavigationItem:(UINavigationItem *)destination sourceNavigationItem:(UINavigationItem *)source {
    if ((self = [super init])) {
        _destinationNavigationItem = destination;
        _sourceNavigationItem = source;
    }
    return self;
}

- (void)reloadDestinationItemFromSource {
    [[self class] transferPropertiesFromItem:_sourceNavigationItem toDestinationItem:_destinationNavigationItem];
}
@end

// MARK: - Drag session properties

@implementation _UIDragSessionProperties
@synthesize _supportsSystemDrag = __supportsSystemDrag, _rotatable = __rotatable, _resizable = __resizable;
@synthesize _wantsElasticEffects = __wantsElasticEffects, _confineToLocalDevice = __confineToLocalDevice;
@synthesize _avoidsKeyboardSuppression = __avoidsKeyboardSuppression;
@synthesize _minimumResizableSize = __minimumResizableSize, _maximumResizableSize = __maximumResizableSize;
@end

// MARK: - UITextMultiTapRecognizer

// Same ivars, in the same order, as the iOS 16 UIKitCore class of this name, so that its method implementations
// (copied below) address them at the right offsets. Ownership is unretained: whatever the copied code retains
// is leaked rather than over-released.
@implementation UITextMultiTapRecognizer {
    __unsafe_unretained id _target;
    SEL _tapAction;
    __unsafe_unretained id _tapRecognizer;
    unsigned long long _tapCount;
    unsigned long long _touchDownCount;
    BOOL _sendTapAction;
    BOOL _recognizesOnSubsequentTouchDowns;
    long long _requiredButtonMask;
}

+ (void)load {
    Class real = objc_getClass("UITextMultiTapRecognizer");
    Class mine = [self class];
    if (!real || real == mine) return;
    unsigned int count = 0;
    Method *methods = class_copyMethodList(real, &count);
    for (unsigned int i = 0; i < count; i++) {
        SEL name = method_getName(methods[i]);
        class_addMethod(mine, name, method_getImplementation(methods[i]), method_getTypeEncoding(methods[i]));
    }
    free(methods);
    Protocol *delegate = objc_getProtocol("UITapRecognizerDelegate");
    if (delegate) class_addProtocol(mine, delegate);
}

// Declared for the compiler; the implementations come from the real class.
@dynamic tapCount, numberOfTouchesRequired, minimumNumberOfTapsRequired, maximumTouchDownDuration, maximumIntervalBetweenTaps;
@dynamic allowableMovement, recognizesOnSubsequentTouchDowns, requiredButtonMask, touchesForTap, location;
@end

// The class is registered as EncoreUITextMultiTapRecognizer (the runtime name also names the exported symbol), while
// SwiftUI binds `_OBJC_CLASS_$_UITextMultiTapRecognizer`: export that name as an alias of the same class object.
__asm__(
    ".globl _OBJC_CLASS_$_UITextMultiTapRecognizer\n"
    ".set _OBJC_CLASS_$_UITextMultiTapRecognizer, _OBJC_CLASS_$_EncoreUITextMultiTapRecognizer\n");
