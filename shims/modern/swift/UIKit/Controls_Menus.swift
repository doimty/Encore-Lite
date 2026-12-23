// Controls slice: UIMenu / UIAction / UICommand / UIKeyCommand initializers that gained subtitle,
// selectedImage and preferredImageVisibility in iOS 17 / 27.
//
// They forward to the iOS 16 factories through the category initializers in Controls_Menus.m and apply what
// iOS 16 supports (subtitle, preferredElementSize). selectedImage and preferredImageVisibility have no
// iOS 16 counterpart and are ignored.
import Foundation
import CoreGraphics

@available(iOS 27.0, macCatalyst 27.0, tvOS 27.0, *)
extension UIMenu {
    convenience public init(title: String = "", subtitle: String? = nil, image: UIImage? = nil, preferredImageVisibility: UIMenuElement.ImageVisibility = .automatic, identifier: UIMenu.Identifier? = nil, options: UIMenu.Options = [], preferredElementSize: UIMenu.ElementSize = .automatic, children: [UIMenuElement] = []) {
        self.init(encoreTitle: title, subtitle: subtitle, image: image, identifier: identifier, options: options, preferredElementSize: preferredElementSize, children: children)
    }
}

@available(iOS 27.0, macCatalyst 27.0, tvOS 27.0, *)
extension UIAction {
    convenience public init(title: String = "", subtitle: String? = nil, image: UIImage? = nil, selectedImage: UIImage? = nil, preferredImageVisibility: UIMenuElement.ImageVisibility = .automatic, identifier: UIAction.Identifier? = nil, discoverabilityTitle: String? = nil, attributes: UIMenuElement.Attributes = [], state: UIMenuElement.State = .off, handler: @escaping UIActionHandler) {
        self.init(encoreTitle: title, subtitle: subtitle, image: image, identifier: identifier, discoverabilityTitle: discoverabilityTitle, attributes: attributes, state: state, handler: handler)
    }
}

@available(iOS 27.0, macCatalyst 27.0, tvOS 27.0, *)
extension UICommand {
    convenience public init(title: String = "", subtitle: String? = nil, image: UIImage? = nil, selectedImage: UIImage? = nil, preferredImageVisibility: UIMenuElement.ImageVisibility = .automatic, action: Selector, propertyList: Any? = nil, alternates: [UICommandAlternate] = [], discoverabilityTitle: String? = nil, attributes: UIMenuElement.Attributes = [], state: UIMenuElement.State = .off) {
        self.init(encoreTitle: title, subtitle: subtitle, image: image, action: action, propertyList: propertyList, alternates: alternates, discoverabilityTitle: discoverabilityTitle, attributes: attributes, state: state)
    }
}

@available(iOS 27.0, macCatalyst 27.0, tvOS 27.0, *)
extension UIKeyCommand {
    convenience public init(title: String = "", subtitle: String? = nil, image: UIImage? = nil, selectedImage: UIImage? = nil, preferredImageVisibility: UIMenuElement.ImageVisibility = .automatic, action: Selector, input: String, modifierFlags: UIKeyModifierFlags = [], propertyList: Any? = nil, alternates: [UICommandAlternate] = [], discoverabilityTitle: String? = nil, attributes: UIMenuElement.Attributes = [], state: UIMenuElement.State = .off) {
        self.init(encoreTitle: title, subtitle: subtitle, image: image, action: action, input: input, modifierFlags: modifierFlags, propertyList: propertyList, alternates: alternates, discoverabilityTitle: discoverabilityTitle, attributes: attributes, state: state)
    }
}
