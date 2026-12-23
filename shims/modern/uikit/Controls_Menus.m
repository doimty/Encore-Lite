// Controls slice: category initializers behind the iOS 17/27 menu element Swift inits (see Controls.h).
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import "Controls.h"

// Properties common to every menu element that iOS 16 supports.
static void encoreApplyElementProperties(UIMenuElement *element, NSString *subtitle) {
    if (subtitle && [element respondsToSelector:@selector(setSubtitle:)]) element.subtitle = subtitle;
}

@implementation UIMenu (EncoreControls)
- (instancetype)initEncoreWithTitle:(NSString *)title subtitle:(NSString *)subtitle image:(UIImage *)image
                         identifier:(UIMenuIdentifier)identifier options:(UIMenuOptions)options
               preferredElementSize:(UIMenuElementSize)preferredElementSize children:(NSArray<UIMenuElement *> *)children {
    UIMenu *menu = [UIMenu menuWithTitle:title image:image identifier:identifier options:options children:children];
    encoreApplyElementProperties(menu, subtitle);
    if ([menu respondsToSelector:@selector(setPreferredElementSize:)]) menu.preferredElementSize = preferredElementSize;
    // Replacing self in an init method is the ARC-sanctioned way to hand back a factory-made object.
    self = menu;
    return self;
}
@end

@implementation UIAction (EncoreControls)
- (instancetype)initEncoreWithTitle:(NSString *)title subtitle:(NSString *)subtitle image:(UIImage *)image
                         identifier:(UIActionIdentifier)identifier discoverabilityTitle:(NSString *)discoverabilityTitle
                         attributes:(UIMenuElementAttributes)attributes state:(UIMenuElementState)state
                            handler:(UIActionHandler)handler {
    UIAction *action = [UIAction actionWithTitle:title image:image identifier:identifier handler:handler];
    encoreApplyElementProperties(action, subtitle);
    action.discoverabilityTitle = discoverabilityTitle;
    action.attributes = attributes;
    action.state = state;
    self = action;
    return self;
}
@end

@implementation UICommand (EncoreControls)
- (instancetype)initEncoreWithTitle:(NSString *)title subtitle:(NSString *)subtitle image:(UIImage *)image
                             action:(SEL)action propertyList:(id)propertyList alternates:(NSArray<UICommandAlternate *> *)alternates
               discoverabilityTitle:(NSString *)discoverabilityTitle attributes:(UIMenuElementAttributes)attributes
                              state:(UIMenuElementState)state {
    UICommand *command = [UICommand commandWithTitle:title image:image action:action propertyList:propertyList alternates:alternates];
    encoreApplyElementProperties(command, subtitle);
    command.discoverabilityTitle = discoverabilityTitle;
    command.attributes = attributes;
    command.state = state;
    self = command;
    return self;
}
@end

@implementation UIKeyCommand (EncoreControls)
- (instancetype)initEncoreWithTitle:(NSString *)title subtitle:(NSString *)subtitle image:(UIImage *)image
                             action:(SEL)action input:(NSString *)input modifierFlags:(UIKeyModifierFlags)modifierFlags
                       propertyList:(id)propertyList alternates:(NSArray<UICommandAlternate *> *)alternates
               discoverabilityTitle:(NSString *)discoverabilityTitle attributes:(UIMenuElementAttributes)attributes
                              state:(UIMenuElementState)state {
    UIKeyCommand *command = [UIKeyCommand commandWithTitle:title image:image action:action input:input modifierFlags:modifierFlags
                                              propertyList:propertyList alternates:alternates];
    encoreApplyElementProperties(command, subtitle);
    command.discoverabilityTitle = discoverabilityTitle;
    command.attributes = attributes;
    command.state = state;
    self = command;
    return self;
}
@end
