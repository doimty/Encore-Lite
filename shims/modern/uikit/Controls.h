// Controls cluster helper declarations (see UIKitSeam.h)
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

// iOS 17/27 Swift initializers for menu elements. The ObjC factories (+menuWithTitle:..., +actionWithTitle:...)
// are NS_SWIFT_UNAVAILABLE and not instancetype-returning inits, so a Swift convenience init cannot call them.
// These category initializers replace `self` with the factory result (permitted for ARC init methods) and apply
// the properties iOS 16 supports. selectedImage / preferredImageVisibility have no iOS 16 counterpart.
@interface UIMenu (EncoreControls)
- (instancetype)initEncoreWithTitle:(NSString *)title
                           subtitle:(nullable NSString *)subtitle
                              image:(nullable UIImage *)image
                         identifier:(nullable UIMenuIdentifier)identifier
                            options:(UIMenuOptions)options
               preferredElementSize:(UIMenuElementSize)preferredElementSize
                           children:(NSArray<UIMenuElement *> *)children
    NS_SWIFT_NAME(init(encoreTitle:subtitle:image:identifier:options:preferredElementSize:children:));
@end

@interface UIAction (EncoreControls)
- (instancetype)initEncoreWithTitle:(NSString *)title
                           subtitle:(nullable NSString *)subtitle
                              image:(nullable UIImage *)image
                         identifier:(nullable UIActionIdentifier)identifier
               discoverabilityTitle:(nullable NSString *)discoverabilityTitle
                         attributes:(UIMenuElementAttributes)attributes
                              state:(UIMenuElementState)state
                            handler:(UIActionHandler)handler
    NS_SWIFT_NAME(init(encoreTitle:subtitle:image:identifier:discoverabilityTitle:attributes:state:handler:));
@end

@interface UICommand (EncoreControls)
- (instancetype)initEncoreWithTitle:(NSString *)title
                           subtitle:(nullable NSString *)subtitle
                              image:(nullable UIImage *)image
                             action:(SEL)action
                       propertyList:(nullable id)propertyList
                         alternates:(NSArray<UICommandAlternate *> *)alternates
               discoverabilityTitle:(nullable NSString *)discoverabilityTitle
                         attributes:(UIMenuElementAttributes)attributes
                              state:(UIMenuElementState)state
    NS_SWIFT_NAME(init(encoreTitle:subtitle:image:action:propertyList:alternates:discoverabilityTitle:attributes:state:));
@end

@interface UIKeyCommand (EncoreControls)
- (instancetype)initEncoreWithTitle:(NSString *)title
                           subtitle:(nullable NSString *)subtitle
                              image:(nullable UIImage *)image
                             action:(SEL)action
                              input:(NSString *)input
                      modifierFlags:(UIKeyModifierFlags)modifierFlags
                       propertyList:(nullable id)propertyList
                         alternates:(NSArray<UICommandAlternate *> *)alternates
               discoverabilityTitle:(nullable NSString *)discoverabilityTitle
                         attributes:(UIMenuElementAttributes)attributes
                              state:(UIMenuElementState)state
    NS_SWIFT_NAME(init(encoreTitle:subtitle:image:action:input:modifierFlags:propertyList:alternates:discoverabilityTitle:attributes:state:));
@end

// Classes that exist only on newer iOS (or are defined by other seam slices) are reached by name so this slice
// never needs their class symbols: UIViewControllerTransition, UITextItemMenuConfiguration/Preview,
// UIDocumentViewControllerLaunchOptions. Each returns nil when the class or selector is unavailable.
FOUNDATION_EXPORT id _Nullable EncoreMakeZoomTransition(Class cls, id _Nullable options, id sourceViewProvider) NS_RETURNS_RETAINED;
FOUNDATION_EXPORT id _Nullable EncoreMakeTextItemMenuConfiguration(id _Nullable preview, id menu) NS_RETURNS_RETAINED;
FOUNDATION_EXPORT id _Nullable EncoreMakeTextItemMenuPreview(UIView *_Nullable view) NS_RETURNS_RETAINED;
FOUNDATION_EXPORT void EncoreSetLaunchOptionsBackground(id options, id _Nullable background);
FOUNDATION_EXPORT id _Nullable EncoreGetLaunchOptionsBackground(id options);

// UITextItemMenuConfiguration (defined by the Text slice, iOS 17 API): Swift convenience init(preview:menu:) delegates here.
@interface UITextItemMenuConfiguration (EncoreControls)
- (instancetype)initEncoreWithPreview:(nullable id)preview menu:(UIMenu *)menu NS_SWIFT_NAME(init(encoreWithPreview:menu:));
@end

NS_ASSUME_NONNULL_END
