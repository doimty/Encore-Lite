// Public UIKit classes newer than iOS 16 (tabs, documents, hover styles, scene accessories, text items, ...).
//
// The classes are declared by the iOS 27 SDK headers; this file implements those declarations so the exported
// `_OBJC_CLASS_$_X` symbols are real classes. They hold the state SwiftUI 27 sets and reads back; the parts that
// need the iOS 27 UI (sidebars, zoom transitions, hover effects, menu building) do not exist on iOS 16 and
// are inert. Where an iOS 16 mechanism fits, it is used (feedback generator, document opening).
#import "Scene.h"
#import <objc/message.h>
#import <objc/runtime.h>

#pragma clang diagnostic ignored "-Wunguarded-availability-new"
#pragma clang diagnostic ignored "-Wincomplete-implementation"
#pragma clang diagnostic ignored "-Wobjc-protocol-method-implementation"
#pragma clang diagnostic ignored "-Wmismatched-parameter-types"
#pragma clang diagnostic ignored "-Wnonnull"
#pragma clang diagnostic ignored "-Wobjc-designated-initializers"

typedef UIViewController *_Nullable (^EncoreTabProvider)(UITab *tab);

// `+new` and `-init` are unavailable on several of these classes; the stand-ins still need plain instances.
static id EncoreNew(Class cls) {
    id allocated = ((id (*)(Class, SEL))objc_msgSend)(cls, sel_registerName("alloc"));
    return ((id (*)(id, SEL))objc_msgSend)(allocated, sel_registerName("init"));
}

// MARK: - Tabs

@interface UITab ()
@property (nonatomic, weak, readwrite, nullable) UITabGroup *parent;
@property (nonatomic, strong, readwrite, nullable) UIViewController *viewController;
@property (nonatomic, copy, nullable) EncoreTabProvider encoreProvider;
@property (nonatomic, weak, readwrite, nullable) UITabBarController *tabBarController;
- (void)encoreUpdateItem;
@end

static const char kEncoreTabs = 0, kEncoreTabOfController = 0;
static UITab *EncoreTabOfController(UIViewController *controller) {
    UITab *(^lookup)(void) = controller ? objc_getAssociatedObject(controller, &kEncoreTabOfController) : nil;
    return lookup ? lookup() : nil;
}

@implementation UITab {
    NSString *_identifier;
    BOOL _hidden;
}
@synthesize enabled = _enabled, title = _title, image = _image, selectedImage = _selectedImage, subtitle = _subtitle;
@synthesize badgeValue = _badgeValue, preferredPlacement = _preferredPlacement, userInfo = _userInfo;
@synthesize hiddenByDefault = _hiddenByDefault, allowsHiding = _allowsHiding;
@synthesize parent = _parent, viewController = _viewController, tabBarController = _tabBarController;

- (instancetype)initWithTitle:(NSString *)title
                        image:(UIImage *)image
                   identifier:(NSString *)identifier
       viewControllerProvider:(UIViewController *(^)(UITab *))viewControllerProvider {
    if ((self = [super init])) {
        _title = [title copy] ?: @"";
        _image = image;
        _identifier = [identifier copy] ?: @"";
        _enabled = YES;
        _encoreProvider = [viewControllerProvider copy];
    }
    return self;
}

- (instancetype)init { return [self initWithTitle:@"" image:nil identifier:@"" viewControllerProvider:nil]; }

- (NSString *)identifier { return _identifier; }

- (BOOL)isEnabled { return _enabled; }
- (BOOL)isHidden { return _hidden; }
- (void)setHidden:(BOOL)hidden {
    if (_hidden == hidden) return;
    _hidden = hidden;
    UITabBarController *controller = _tabBarController;
    if (controller) controller.tabs = controller.tabs;      // shows or drops it
}
- (BOOL)isHiddenByDefault { return _hiddenByDefault; }

- (BOOL)hasVisiblePlacement { return !_hidden; }

// The tab's view controller is made on first use, as in UIKit.
- (UIViewController *)viewController {
    if (!_viewController && _encoreProvider) {
        _viewController = _encoreProvider(self);
        __weak UITab *weak = self;
        if (_viewController) objc_setAssociatedObject(_viewController, &kEncoreTabOfController, ^{ return weak; }, OBJC_ASSOCIATION_COPY_NONATOMIC);
        [self encoreUpdateItem];
    }
    return _viewController;
}

// iOS 16's tab bar shows its controllers' items, so a tab writes itself into one.
- (void)encoreUpdateItem {
    if (!_viewController || (!_title.length && !_image)) return;
    UITabBarItem *item = _viewController.tabBarItem;
    item.title = _title;
    item.image = _image;
    item.selectedImage = _selectedImage ?: _image;
    item.badgeValue = _badgeValue;
    item.enabled = _enabled;
    item.accessibilityIdentifier = self.accessibilityIdentifier;
}
- (void)setTitle:(NSString *)title { _title = [title copy]; [self encoreUpdateItem]; }
- (void)setImage:(UIImage *)image { _image = image; [self encoreUpdateItem]; }
- (void)setSelectedImage:(UIImage *)image { _selectedImage = image; [self encoreUpdateItem]; }
- (void)setBadgeValue:(NSString *)value { _badgeValue = [value copy]; [self encoreUpdateItem]; }
- (void)setEnabled:(BOOL)enabled { _enabled = enabled; [self encoreUpdateItem]; }

- (void)_resetViewController { _viewController = nil; }

- (UITabGroup *)managingTabGroup { return _parent; }

- (CGRect)frameInView:(UIView *)view { return CGRectZero; }

- (NSString *)description {
    return [NSString stringWithFormat:@"<%@: %p identifier=%@ title=%@>", [self class], self, _identifier, _title];
}
@end

@implementation UITabGroup {
    NSArray<UITab *> *_children;
    UITab *_selectedChild;
    BOOL _isSidebarDestination;
    BOOL _collapsedByDefault;
}
@synthesize defaultChildIdentifier = _defaultChildIdentifier, allowsReordering = _allowsReordering;
@synthesize displayOrderIdentifiers = _displayOrderIdentifiers, managingNavigationController = _managingNavigationController;
@synthesize sidebarActions = _sidebarActions, sidebarAppearance = _sidebarAppearance;

- (instancetype)initWithTitle:(NSString *)title
                        image:(UIImage *)image
                   identifier:(NSString *)identifier
                     children:(NSArray<UITab *> *)children
       viewControllerProvider:(UIViewController *(^)(UITab *))viewControllerProvider {
    if ((self = [super initWithTitle:title image:image identifier:identifier viewControllerProvider:viewControllerProvider])) {
        _children = @[];
        _displayOrderIdentifiers = @[];
        _sidebarActions = @[];
        self.children = children;
    }
    return self;
}

- (instancetype)initWithTitle:(NSString *)title
                        image:(UIImage *)image
                   identifier:(NSString *)identifier
       viewControllerProvider:(UIViewController *(^)(UITab *))viewControllerProvider {
    return [self initWithTitle:title image:image identifier:identifier children:@[] viewControllerProvider:viewControllerProvider];
}

- (NSArray<UITab *> *)children { return _children ?: @[]; }

- (void)setChildren:(NSArray<UITab *> *)children {
    _children = [children copy] ?: @[];
    for (UITab *child in _children) child.parent = self;
    if (_selectedChild && ![_children containsObject:_selectedChild]) _selectedChild = nil;
}

- (UITab *)selectedChild {
    if (_selectedChild) return _selectedChild;
    UITab *defaultChild = _defaultChildIdentifier ? [self tabForIdentifier:_defaultChildIdentifier] : nil;
    return defaultChild ?: _children.firstObject;
}

- (void)setSelectedChild:(UITab *)selectedChild { _selectedChild = selectedChild; }

- (NSArray<UITab *> *)displayOrder {
    if (!_displayOrderIdentifiers.count) return self.children;
    NSMutableArray<UITab *> *ordered = [NSMutableArray array];
    for (NSString *identifier in _displayOrderIdentifiers) {
        UITab *tab = [self tabForIdentifier:identifier];
        if (tab && ![ordered containsObject:tab]) [ordered addObject:tab];
    }
    for (UITab *tab in self.children) if (![ordered containsObject:tab]) [ordered addObject:tab];
    return ordered;
}

- (UITab *)tabForIdentifier:(NSString *)identifier {
    for (UITab *child in self.children) {
        if ([child.identifier isEqualToString:identifier]) return child;
        if ([child isKindOfClass:[UITabGroup class]]) {
            UITab *nested = [(UITabGroup *)child tabForIdentifier:identifier];
            if (nested) return nested;
        }
    }
    return nil;
}

- (BOOL)isSidebarDestination { return _isSidebarDestination; }
- (void)setIsSidebarDestination:(BOOL)destination { _isSidebarDestination = destination; }
- (BOOL)isCollapsedByDefault { return _collapsedByDefault; }
- (void)setCollapsedByDefault:(BOOL)collapsedByDefault { _collapsedByDefault = collapsedByDefault; }
@end

// MARK: - UITabBarController with tabs, on the view controllers iOS 16 has

static NSArray<UITab *> *EncoreTabs(UITabBarController *self) { return objc_getAssociatedObject(self, &kEncoreTabs) ?: @[]; }

static UITab *EncoreFindTab(NSArray<UITab *> *tabs, NSString *identifier) {
    for (UITab *tab in tabs) {
        if ([tab.identifier isEqualToString:identifier]) return tab;
        UITab *nested = [tab isKindOfClass:UITabGroup.class] ? [(UITabGroup *)tab tabForIdentifier:identifier] : nil;
        if (nested) return nested;
    }
    return nil;
}

static void EncoreSetTabs(UITabBarController *self, NSArray<UITab *> *tabs, BOOL animated) {
    UIViewController *selected = self.selectedViewController;
    objc_setAssociatedObject(self, &kEncoreTabs, [tabs copy], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    NSMutableArray *controllers = [NSMutableArray array];
    for (UITab *tab in tabs) {
        if (![tab isKindOfClass:UITab.class]) continue;
        tab.tabBarController = self;
        if (tab.hidden) continue;
        UIViewController *controller = tab.viewController;
        // A group without a controller of its own shows its selected child.
        if (!controller && [tab isKindOfClass:UITabGroup.class]) controller = [(UITabGroup *)tab selectedChild].viewController;
        if (controller) [controllers addObject:controller];
    }
    [self setViewControllers:controllers animated:animated];
    if (selected && [controllers containsObject:selected]) self.selectedViewController = selected;
}

static UITab *EncoreSelectedTab(UITabBarController *self) { return EncoreTabOfController(self.selectedViewController); }

// A delegate written for tabs hears nothing from iOS 16, which reports view controllers. Give its class the older methods.
static void EncoreBridgeDelegate(id delegate) {
    if (!delegate) return;
    Class cls = object_getClass(delegate);
    SEL shouldTab = sel_registerName("tabBarController:shouldSelectTab:"), didTab = sel_registerName("tabBarController:didSelectTab:previousTab:");
    SEL shouldOld = sel_registerName("tabBarController:shouldSelectViewController:"), didOld = sel_registerName("tabBarController:didSelectViewController:");
    static const char kPrevious = 0;
    BOOL wantsShould = [delegate respondsToSelector:shouldTab], wantsDid = [delegate respondsToSelector:didTab];
    if ((wantsShould || wantsDid) && ![delegate respondsToSelector:shouldOld])
        class_addMethod(cls, shouldOld, imp_implementationWithBlock(^BOOL(id self, UITabBarController *controller, UIViewController *next) {
            UITab *previous = EncoreSelectedTab(controller), *tab = EncoreTabOfController(next);
            objc_setAssociatedObject(controller, &kPrevious, previous, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            return !tab || !wantsShould || ((BOOL (*)(id, SEL, id, id))objc_msgSend)(self, shouldTab, controller, tab);
        }), "B@:@@");
    if (wantsDid && ![delegate respondsToSelector:didOld])
        class_addMethod(cls, didOld, imp_implementationWithBlock(^(id self, UITabBarController *controller, UIViewController *selected) {
            UITab *tab = EncoreTabOfController(selected);
            if (tab) ((void (*)(id, SEL, id, id, id))objc_msgSend)(self, didTab, controller, tab, objc_getAssociatedObject(controller, &kPrevious));
        }), "v@:@@");
}

// Replaces the plain storage UIKitSelectorTable.inc gives the same names.
__attribute__((constructor)) static void EncoreInstallTabs(void) {
    Class cls = UITabBarController.class;
    class_replaceMethod(cls, sel_registerName("tabs"), (IMP)EncoreTabs, "@@:");
    class_replaceMethod(cls, sel_registerName("setTabs:"), imp_implementationWithBlock(^(UITabBarController *self, NSArray *tabs) {
        EncoreSetTabs(self, tabs, NO);
    }), "v@:@");
    class_replaceMethod(cls, sel_registerName("setTabs:animated:"), imp_implementationWithBlock(^(UITabBarController *self, NSArray *tabs, BOOL animated) {
        EncoreSetTabs(self, tabs, animated);
    }), "v@:@B");
    class_replaceMethod(cls, sel_registerName("tabForIdentifier:"), imp_implementationWithBlock(^UITab *(UITabBarController *self, NSString *identifier) {
        return EncoreFindTab(EncoreTabs(self), identifier);
    }), "@@:@");
    class_replaceMethod(cls, sel_registerName("selectedTab"), imp_implementationWithBlock(^UITab *(UITabBarController *self) {
        return EncoreSelectedTab(self);
    }), "@@:");
    class_replaceMethod(cls, sel_registerName("setSelectedTab:"), imp_implementationWithBlock(^(UITabBarController *self, UITab *tab) {
        for (UITab *root = tab; root; root = root.parent)
            if (root.viewController && [self.viewControllers containsObject:root.viewController]) { self.selectedViewController = root.viewController; return; }
    }), "v@:@");
    class_replaceMethod(UIViewController.class, sel_registerName("tab"), imp_implementationWithBlock(^UITab *(UIViewController *self) {
        return EncoreTabOfController(self);
    }), "@@:");
    Method set = class_getInstanceMethod(cls, @selector(setDelegate:));
    void (*original)(id, SEL, id) = (void (*)(id, SEL, id))method_getImplementation(set);
    method_setImplementation(set, imp_implementationWithBlock(^(UITabBarController *self, id delegate) {
        EncoreBridgeDelegate(delegate);      // before UIKit caches what the delegate responds to
        original(self, @selector(setDelegate:), delegate);
    }));
}

@implementation UISearchTab
@synthesize automaticallyActivatesSearch = _automaticallyActivatesSearch;

+ (NSString *)identifier { return @"Tab.Search"; }

- (instancetype)initWithViewControllerProvider:(UIViewController *(^)(UITab *))viewControllerProvider {
    return [super initWithTitle:NSLocalizedStringFromTableInBundle(@"Search", nil, [NSBundle bundleForClass:[UIView class]], nil)
                          image:[UIImage systemImageNamed:@"magnifyingglass"]
                     identifier:[UISearchTab identifier]
         viewControllerProvider:viewControllerProvider];
}

- (instancetype)initWithTitle:(NSString *)title
                        image:(UIImage *)image
                   identifier:(NSString *)identifier
       viewControllerProvider:(UIViewController *(^)(UITab *))viewControllerProvider {
    return [self initWithViewControllerProvider:viewControllerProvider];
}
@end

@implementation UITabAccessory
@synthesize contentView = _contentView;

- (instancetype)initWithContentView:(UIView *)contentView {
    if ((self = [super init])) _contentView = contentView;
    return self;
}
@end

// MARK: - Documents

@implementation UIDocumentViewControllerLaunchOptions {
    UIMenu *_primaryMenu;
    UIMenu *_secondaryMenu;
    NSArray *_overridePasteActionUTTypes;
}
@synthesize browserViewController = _browserViewController, title = _title, subtitle = _subtitle;
@synthesize primaryAction = _primaryAction, secondaryAction = _secondaryAction, documentTargetView = _documentTargetView;
@synthesize foregroundAccessoryView = _foregroundAccessoryView, backgroundAccessoryView = _backgroundAccessoryView;
@synthesize background = _background;

+ (UIAction *)createDocumentActionWithIntent:(UIDocumentCreationIntent)intent {
    return [UIAction actionWithTitle:NSLocalizedStringFromTableInBundle(@"Create Document", nil, [NSBundle bundleForClass:[UIView class]], nil)
                               image:[UIImage systemImageNamed:@"doc.badge.plus"]
                          identifier:nil
                             handler:^(__kindof UIAction *action) {}];
}

- (void)_setPrimaryMenu:(UIMenu *)menu { _primaryMenu = menu; }
- (void)_setSecondaryMenu:(UIMenu *)menu { _secondaryMenu = menu; }
- (void)_setOverridePasteActionUTTypes:(NSArray *)types { _overridePasteActionUTTypes = [types copy]; }
@end

@implementation UIDocumentViewController {
    UIDocumentViewControllerLaunchOptions *_launchOptions;
    UIBarButtonItemGroup *_undoRedoItemGroup;
}
@synthesize document = _document;

- (instancetype)initWithDocument:(UIDocument *)document {
    if ((self = [super initWithNibName:nil bundle:nil])) _document = document;
    return self;
}

- (UIDocumentViewControllerLaunchOptions *)launchOptions {
    if (!_launchOptions) _launchOptions = [[UIDocumentViewControllerLaunchOptions alloc] init];
    return _launchOptions;
}

- (void)setLaunchOptions:(UIDocumentViewControllerLaunchOptions *)launchOptions { _launchOptions = launchOptions; }

- (void)navigationItemDidUpdate {}

- (void)documentDidOpen {}

- (void)openDocumentWithCompletionHandler:(void (^)(BOOL))completionHandler {
    UIDocument *document = _document;
    if (!document) {
        if (completionHandler) completionHandler(NO);
        return;
    }
    __weak UIDocumentViewController *weakSelf = self;
    [document openWithCompletionHandler:^(BOOL success) {
        if (success) [weakSelf documentDidOpen];
        if (completionHandler) completionHandler(success);
    }];
}

- (UIBarButtonItemGroup *)undoRedoItemGroup {
    if (!_undoRedoItemGroup) {
        __weak UIDocumentViewController *weakSelf = self;
        UIBarButtonItem *undo = [[UIBarButtonItem alloc] initWithPrimaryAction:
            [UIAction actionWithTitle:@"" image:[UIImage systemImageNamed:@"arrow.uturn.backward"] identifier:nil
                              handler:^(__kindof UIAction *action) { [weakSelf.undoManager undo]; }]];
        UIBarButtonItem *redo = [[UIBarButtonItem alloc] initWithPrimaryAction:
            [UIAction actionWithTitle:@"" image:[UIImage systemImageNamed:@"arrow.uturn.forward"] identifier:nil
                              handler:^(__kindof UIAction *action) { [weakSelf.undoManager redo]; }]];
        _undoRedoItemGroup = [[UIBarButtonItemGroup alloc] initWithBarButtonItems:@[undo, redo] representativeItem:nil];
    }
    return _undoRedoItemGroup;
}
@end

// MARK: - Hover style

@implementation UIHoverStyle
@synthesize effect = _effect, shape = _shape, enabled = _enabled;

+ (instancetype)styleWithEffect:(id<UIHoverEffect>)effect shape:(UIShape *)shape {
    UIHoverStyle *style = [[self alloc] initEncore];
    style->_effect = effect;
    style->_shape = shape;
    return style;
}

+ (instancetype)styleWithShape:(UIShape *)shape { return [self styleWithEffect:nil shape:shape]; }

+ (instancetype)automaticStyle { return [self styleWithEffect:nil shape:nil]; }

- (instancetype)initEncore {
    if ((self = [super init])) _enabled = YES;
    return self;
}

- (BOOL)isEnabled { return _enabled; }

- (id)copyWithZone:(NSZone *)zone {
    UIHoverStyle *copy = [[[self class] allocWithZone:zone] initEncore];
    copy->_effect = _effect;
    copy->_shape = _shape;
    copy->_enabled = _enabled;
    return copy;
}
@end

// MARK: - Main menu

@implementation UIMainMenuSystemConfiguration
@synthesize newScenePreference = _newScenePreference, documentPreference = _documentPreference, printingPreference = _printingPreference;
@synthesize findingPreference = _findingPreference, toolbarPreference = _toolbarPreference, sidebarPreference = _sidebarPreference;
@synthesize inspectorPreference = _inspectorPreference, textFormattingPreference = _textFormattingPreference;
@synthesize findingConfiguration = _findingConfiguration;

+ (instancetype)_compatibilityConfiguration { return [[self alloc] init]; }

- (id)copyWithZone:(NSZone *)zone {
    UIMainMenuSystemConfiguration *copy = [[[self class] allocWithZone:zone] init];
    copy->_newScenePreference = _newScenePreference;
    copy->_documentPreference = _documentPreference;
    copy->_printingPreference = _printingPreference;
    copy->_findingPreference = _findingPreference;
    copy->_toolbarPreference = _toolbarPreference;
    copy->_sidebarPreference = _sidebarPreference;
    copy->_inspectorPreference = _inspectorPreference;
    copy->_textFormattingPreference = _textFormattingPreference;
    return copy;
}
@end

@implementation UIMainMenuSystem {
    UIMainMenuSystemConfiguration *_configuration;
    void (^_buildHandler)(id<UIMenuBuilder>);
}

// UIMenuSystem has no usable initializer on iOS 16; the base NSObject one is enough for the stand-in.
+ (UIMainMenuSystem *)sharedSystem {
    static UIMainMenuSystem *shared;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        id allocated = [UIMainMenuSystem alloc];
        shared = ((id (*)(id, SEL))objc_msgSend)(allocated, sel_registerName("init"));
    });
    return shared;
}

// The application's menu builder (UIResponder buildMenuWithBuilder:) is what builds menus on iOS 16.
- (void)setBuildConfiguration:(UIMainMenuSystemConfiguration *)configuration buildHandler:(void (^)(id<UIMenuBuilder>))buildHandler {
    _configuration = [configuration copy];
    _buildHandler = [buildHandler copy];
    [[UIMenuSystem mainSystem] setNeedsRebuild];
}

- (void)_setOverrideBuildConfiguration:(UIMainMenuSystemConfiguration *)configuration overrideBuildHandler:(void (^)(id<UIMenuBuilder>))handler {
    [self setBuildConfiguration:configuration buildHandler:handler];
}

- (void)setNeedsRebuild { [[UIMenuSystem mainSystem] setNeedsRebuild]; }
@end

// MARK: - Scene accessories and closure confirmation

@implementation UISceneAccessory {
    UISceneConfiguration *_configuration;
    id _userInfo;
}

+ (instancetype)externalNonInteractiveSceneAccessoryWithConfiguration:(UISceneConfiguration *)sceneConfiguration {
    return [self externalNonInteractiveSceneAccessoryWithConfiguration:sceneConfiguration userInfo:nil];
}

+ (instancetype)externalNonInteractiveSceneAccessoryWithConfiguration:(UISceneConfiguration *)sceneConfiguration userInfo:(id)userInfo {
    UISceneAccessory *accessory = EncoreNew(self);
    accessory->_configuration = sceneConfiguration;
    accessory->_userInfo = userInfo;
    return accessory;
}
@end

@implementation UISceneAccessoryRegistration
@synthesize enabled = _enabled;
- (BOOL)isAvailable { return NO; }
- (BOOL)isEnabled { return _enabled; }
@end

@interface UISceneClosureConfirmation ()
@property (nonatomic, copy, nullable) NSString *_title;
@property (nonatomic, copy, nullable) NSString *_message;
@property (nonatomic, copy, nullable) NSArray *_sceneClosureActions;
@property (nonatomic, retain, nullable) UIColor *_tintColor;
@end

@implementation UISceneClosureConfirmation
@synthesize _title = __title, _message = __message, _sceneClosureActions = __sceneClosureActions, _tintColor = __tintColor;

+ (instancetype)confirmationWithTitle:(NSString *)title message:(NSString *)message actions:(NSArray<UIAlertAction *> *)actions {
    UISceneClosureConfirmation *confirmation = EncoreNew(self);
    confirmation->__title = [title copy];
    confirmation->__message = [message copy];
    confirmation->__sceneClosureActions = [actions copy] ?: @[];
    return confirmation;
}

+ (BOOL)supportsSecureCoding { return YES; }

- (id)copyWithZone:(NSZone *)zone { return self; }
- (void)encodeWithCoder:(NSCoder *)coder {}
- (instancetype)initWithCoder:(NSCoder *)coder { return [super init]; }
@end

// MARK: - Haptics

// iOS 17.5 made feedback generators view interactions, with location-taking variants. SwiftUI 27 adds them to
// views (sensoryFeedback), so they need the UIInteraction methods; the haptic itself does not depend on a view.
@interface UIFeedbackGenerator (EncoreInteraction)
@end
@implementation UIFeedbackGenerator (EncoreInteraction)
+ (void)load { class_addProtocol(self, @protocol(UIInteraction)); }
- (UIView *)view { return [objc_getAssociatedObject(self, @selector(view)) anyObject]; }
- (void)willMoveToView:(UIView *)view {}
- (void)didMoveToView:(UIView *)view {
    NSHashTable *table = [NSHashTable weakObjectsHashTable];
    if (view) [table addObject:view];
    objc_setAssociatedObject(self, @selector(view), table, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
+ (instancetype)feedbackGeneratorForView:(UIView *)view {
    UIFeedbackGenerator *generator = [[self alloc] init];
    [view addInteraction:(id<UIInteraction>)generator];
    return generator;
}
@end

@interface UIImpactFeedbackGenerator (EncoreLocation)
@end
@implementation UIImpactFeedbackGenerator (EncoreLocation)
+ (instancetype)feedbackGeneratorWithStyle:(UIImpactFeedbackStyle)style forView:(UIView *)view {
    UIImpactFeedbackGenerator *generator = [[self alloc] initWithStyle:style];
    [view addInteraction:(id<UIInteraction>)generator];
    return generator;
}
- (void)impactOccurredAtLocation:(CGPoint)location { [self impactOccurred]; }
- (void)impactOccurredWithIntensity:(CGFloat)intensity atLocation:(CGPoint)location { [self impactOccurredWithIntensity:intensity]; }
@end

@interface UISelectionFeedbackGenerator (EncoreLocation)
@end
@implementation UISelectionFeedbackGenerator (EncoreLocation)
- (void)selectionChangedAtLocation:(CGPoint)location { [self selectionChanged]; }
@end

@interface UINotificationFeedbackGenerator (EncoreLocation)
@end
@implementation UINotificationFeedbackGenerator (EncoreLocation)
- (void)notificationOccurred:(UINotificationFeedbackType)type atLocation:(CGPoint)location { [self notificationOccurred:type]; }
@end

@implementation UICanvasFeedbackGenerator {
    UISelectionFeedbackGenerator *_encoreGenerator;
}

- (UISelectionFeedbackGenerator *)encoreGenerator {
    if (!_encoreGenerator) _encoreGenerator = [[UISelectionFeedbackGenerator alloc] init];
    return _encoreGenerator;
}

// Feedback runs through a selection generator; the base class only needs a configuration class it can build.
+ (Class)_configurationClass {
    SEL selector = sel_registerName("_configurationClass");
    Class generator = [UISelectionFeedbackGenerator class];
    return [generator respondsToSelector:selector] ? ((Class (*)(id, SEL))objc_msgSend)(generator, selector) : Nil;
}

- (instancetype)initWithView:(UIView *)view { return [self init]; }

- (void)alignmentOccurredAtLocation:(CGPoint)location { [[self encoreGenerator] selectionChanged]; }
- (void)pathCompletedAtLocation:(CGPoint)location { [[self encoreGenerator] selectionChanged]; }
@end

// MARK: - Text formatting

@implementation UITextFormattingViewControllerComponent
@synthesize componentKey = _componentKey, preferredSize = _preferredSize;

- (instancetype)initWithComponentKey:(UITextFormattingViewControllerComponentKey)componentKey
                       preferredSize:(UITextFormattingViewControllerComponentSize)preferredSize {
    if ((self = [super init])) {
        _componentKey = [componentKey copy];
        _preferredSize = preferredSize;
    }
    return self;
}

+ (BOOL)supportsSecureCoding { return YES; }
- (id)copyWithZone:(NSZone *)zone { return self; }
- (void)encodeWithCoder:(NSCoder *)coder {
    [coder encodeObject:_componentKey forKey:@"componentKey"];
    [coder encodeInteger:_preferredSize forKey:@"preferredSize"];
}
- (instancetype)initWithCoder:(NSCoder *)coder {
    return [self initWithComponentKey:[coder decodeObjectOfClass:[NSString class] forKey:@"componentKey"]
                        preferredSize:(UITextFormattingViewControllerComponentSize)[coder decodeIntegerForKey:@"preferredSize"]];
}
@end

@implementation UITextFormattingViewControllerComponentGroup
@synthesize components = _components;

- (instancetype)initWithComponents:(NSArray<UITextFormattingViewControllerComponent *> *)components {
    if ((self = [super init])) _components = [components copy] ?: @[];
    return self;
}

+ (BOOL)supportsSecureCoding { return YES; }
- (id)copyWithZone:(NSZone *)zone { return self; }
- (void)encodeWithCoder:(NSCoder *)coder { [coder encodeObject:_components forKey:@"components"]; }
- (instancetype)initWithCoder:(NSCoder *)coder {
    NSSet *classes = [NSSet setWithObjects:[NSArray class], [UITextFormattingViewControllerComponent class], nil];
    return [self initWithComponents:[coder decodeObjectOfClasses:classes forKey:@"components"]];
}
@end

@implementation UITextFormattingViewControllerConfiguration
@synthesize groups = _groups, formattingStyles = _formattingStyles, fontPickerConfiguration = _fontPickerConfiguration;

- (instancetype)init { return [self initWithGroups:@[]]; }

- (instancetype)initWithGroups:(NSArray<UITextFormattingViewControllerComponentGroup *> *)groups {
    if ((self = [super init])) _groups = [groups copy] ?: @[];
    return self;
}

+ (BOOL)supportsSecureCoding { return YES; }

- (id)copyWithZone:(NSZone *)zone {
    UITextFormattingViewControllerConfiguration *copy = [[[self class] allocWithZone:zone] initWithGroups:_groups];
    copy->_formattingStyles = [_formattingStyles copy];
    copy->_fontPickerConfiguration = [_fontPickerConfiguration copy];
    return copy;
}

- (void)encodeWithCoder:(NSCoder *)coder { [coder encodeObject:_groups forKey:@"groups"]; }
- (instancetype)initWithCoder:(NSCoder *)coder {
    NSSet *classes = [NSSet setWithObjects:[NSArray class], [UITextFormattingViewControllerComponentGroup class], nil];
    return [self initWithGroups:[coder decodeObjectOfClasses:classes forKey:@"groups"]];
}
@end

// MARK: - Text items

@interface UITextItem ()
@property (nonatomic, assign, readwrite) UITextItemContentType contentType;
@property (nonatomic, assign, readwrite) NSRange range;
@property (nonatomic, strong, nullable, readwrite) NSURL *link;
@property (nonatomic, strong, nullable, readwrite) NSTextAttachment *textAttachment;
@property (nonatomic, strong, nullable, readwrite) NSString *tagIdentifier;
@end

@implementation UITextItem
@synthesize contentType = _contentType, range = _range, link = _link, textAttachment = _textAttachment, tagIdentifier = _tagIdentifier;

- (instancetype)init { return [super init]; }

// The link items UIKit hands to text item delegates; `context` carries the link's range in 27 and is not needed here.
+ (instancetype)_itemWithLink:(NSURL *)link context:(id)context {
    UITextItem *item = EncoreNew(self);
    item->_contentType = UITextItemContentTypeLink;
    item->_link = link;
    return item;
}
@end

@interface UITextItemMenuConfiguration ()
@property (nonatomic, readonly, nullable) UIMenu *menu;
@end

@implementation UITextItemMenuConfiguration {
    UITextItemMenuPreview *_preview;
    UIMenu *_menu;
}
@synthesize menu = _menu;

+ (instancetype)configurationWithMenu:(UIMenu *)menu { return [self configurationWithPreview:nil menu:menu]; }

+ (instancetype)configurationWithPreview:(UITextItemMenuPreview *)preview menu:(UIMenu *)menu {
    UITextItemMenuConfiguration *configuration = EncoreNew(self);
    configuration->_preview = preview;
    configuration->_menu = menu;
    return configuration;
}
@end

// MARK: - Transitions

@interface UIZoomTransitionOptions ()
@property (nonatomic, setter=set_popPreemptsPushInSwiftUIEnabled:) BOOL _popPreemptsPushInSwiftUIEnabled;
@end

@implementation UIZoomTransitionOptions
@synthesize interactiveDismissShouldBegin = _interactiveDismissShouldBegin, alignmentRectProvider = _alignmentRectProvider;
@synthesize dimmingColor = _dimmingColor, dimmingVisualEffect = _dimmingVisualEffect;
@synthesize _popPreemptsPushInSwiftUIEnabled = __popPreemptsPushInSwiftUIEnabled;

- (id)copyWithZone:(NSZone *)zone {
    UIZoomTransitionOptions *copy = [[[self class] allocWithZone:zone] init];
    copy->_interactiveDismissShouldBegin = [_interactiveDismissShouldBegin copy];
    copy->_alignmentRectProvider = [_alignmentRectProvider copy];
    copy->_dimmingColor = _dimmingColor;
    copy->_dimmingVisualEffect = _dimmingVisualEffect;
    copy->__popPreemptsPushInSwiftUIEnabled = __popPreemptsPushInSwiftUIEnabled;
    return copy;
}
@end

// iOS 16 has no zoom transitions: the transition objects keep what they were made with, and view controllers
// that adopt them present with their regular transition.
@implementation UIViewControllerTransition {
    NSString *_kind;
    UIZoomTransitionOptions *_options;
    id _sourceProvider;
}

+ (instancetype)encoreTransitionOfKind:(NSString *)kind options:(UIZoomTransitionOptions *)options provider:(id)provider {
    UIViewControllerTransition *transition = EncoreNew(self);
    transition->_kind = kind;
    transition->_options = options;
    transition->_sourceProvider = [provider copy];
    return transition;
}

+ (instancetype)zoomWithOptions:(UIZoomTransitionOptions *)options sourceViewProvider:(UIView *(^)(UIZoomTransitionSourceViewProviderContext *))sourceViewProvider {
    return [self encoreTransitionOfKind:@"zoom" options:options provider:sourceViewProvider];
}

+ (instancetype)zoomWithOptions:(UIZoomTransitionOptions *)options sourceBarButtonItemProvider:(UIBarButtonItem *(^)(UIZoomTransitionSourceViewProviderContext *))sourceBarButtonItemProvider {
    return [self encoreTransitionOfKind:@"zoom" options:options provider:sourceBarButtonItemProvider];
}

+ (instancetype)_zoomWithOptions:(UIZoomTransitionOptions *)options sourceItemProvider:(id)sourceItemProvider {
    return [self encoreTransitionOfKind:@"zoom" options:options provider:sourceItemProvider];
}

+ (instancetype)coverVerticalTransition { return [self encoreTransitionOfKind:@"coverVertical" options:nil provider:nil]; }
+ (instancetype)flipHorizontalTransition { return [self encoreTransitionOfKind:@"flipHorizontal" options:nil provider:nil]; }
+ (instancetype)crossDissolveTransition { return [self encoreTransitionOfKind:@"crossDissolve" options:nil provider:nil]; }
+ (instancetype)partialCurlTransition { return [self encoreTransitionOfKind:@"partialCurl" options:nil provider:nil]; }
@end

// MARK: - Scroll edge effect style

@implementation UIScrollEdgeEffectStyle {
    NSString *_name;
}

+ (instancetype)encoreStyleNamed:(NSString *)name {
    UIScrollEdgeEffectStyle *style = EncoreNew(self);
    style->_name = name;
    return style;
}

+ (instancetype)automaticStyle { return [self encoreStyleNamed:@"automatic"]; }
+ (instancetype)hardStyle { return [self encoreStyleNamed:@"hard"]; }
+ (instancetype)softStyle { return [self encoreStyleNamed:@"soft"]; }
+ (instancetype)_clearStyle { return [self encoreStyleNamed:@"clear"]; }
+ (instancetype)_messagesStyle { return [self encoreStyleNamed:@"messages"]; }
+ (instancetype)_photosStyle { return [self encoreStyleNamed:@"photos"]; }
+ (instancetype)_safariStyle { return [self encoreStyleNamed:@"safari"]; }

- (NSString *)_pocketDebugDescription { return _name; }
@end
