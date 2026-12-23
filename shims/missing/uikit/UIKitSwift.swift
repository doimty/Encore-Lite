// UIKit's Swift-only additions of iOS 17/18. Built with module ABI name UIKit; the SDK's UIKit is not imported
// (UIKitSeam.h). UITraitDefinition and UITraitOverrides belong to shims/trait-storage (stub/TraitStub.swift).
import Foundation
import ObjectiveC
import EncoreTraitStub

// MARK: - UIAction

extension UIAction {
    // iOS 16 actions have no selectedImage.
    public convenience init(title: String = "", subtitle: String? = nil, image: UIImage? = nil,
                            selectedImage: UIImage? = nil, identifier: UIActionIdentifier? = nil,
                            discoverabilityTitle: String? = nil, attributes: UIMenuElementAttributes = [],
                            state: UIMenuElementState = .off, handler: @escaping UIActionHandler) {
        self.init(title: title, image: image, identifier: identifier, handler: handler)
        self.subtitle = subtitle
        self.discoverabilityTitle = discoverabilityTitle
        self.attributes = attributes
        self.state = state
    }
}

// MARK: - Shapes and hover effects

public struct UIShape {
    let object: AnyObject
    public static var circle: UIShape { UIShape(object: EncoreShape.circle()) }
}

public protocol UIHoverEffect {
    var _encoreEffectName: String { get }
}
public struct UIHoverHighlightEffect: UIHoverEffect {
    public init() {}
    public var _encoreEffectName: String { "highlight" }
}
public struct UIHoverLiftEffect: UIHoverEffect {
    public init() {}
    public var _encoreEffectName: String { "lift" }
}
extension UIHoverEffect where Self == UIHoverHighlightEffect {
    public static var highlight: UIHoverHighlightEffect { UIHoverHighlightEffect() }
}
extension UIHoverEffect where Self == UIHoverLiftEffect {
    public static var lift: UIHoverLiftEffect { UIHoverLiftEffect() }
}

extension UIHoverStyle {
    public convenience init<Effect: UIHoverEffect>(effect: Effect, shape: UIShape? = nil) {
        self.init(encoreEffect: effect._encoreEffectName as NSString, shape: shape?.object)
    }
}

// MARK: - UIPresentationController.traitOverrides

private final class OverridesBox {
    var value: UITraitOverrides
    init(_ value: UITraitOverrides) { self.value = value }
}
private let overridesKey = UnsafeMutableRawPointer.allocate(byteCount: 1, alignment: 1)

extension UIPresentationController {
    public var traitOverrides: UITraitOverrides {
        get {
            if let box = objc_getAssociatedObject(self, overridesKey) as? OverridesBox { return box.value }
            let value = UITraitOverrides()
            objc_setAssociatedObject(self, overridesKey, OverridesBox(value), .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
            return value
        }
        set {
            objc_setAssociatedObject(self, overridesKey, OverridesBox(newValue), .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
            // Apply the traits that change how a presentation looks through iOS 16's override collection.
            var parts: [UITraitCollection] = []
            if newValue.contains(UITraitUserInterfaceStyle.self) {
                parts.append(UITraitCollection(userInterfaceStyle: newValue[UITraitUserInterfaceStyle.self]))
            }
            if newValue.contains(UITraitHorizontalSizeClass.self) {
                parts.append(UITraitCollection(horizontalSizeClass: newValue[UITraitHorizontalSizeClass.self]))
            }
            if newValue.contains(UITraitVerticalSizeClass.self) {
                parts.append(UITraitCollection(verticalSizeClass: newValue[UITraitVerticalSizeClass.self]))
            }
            overrideTraitCollection = parts.isEmpty ? nil : UITraitCollection(traitsFrom: parts)
        }
    }
}

// MARK: - Trait change registration

public protocol UITraitChangeObservable {
    func registerForTraitChanges<TraitEnvironment: UITraitEnvironment>(
        _ traits: [any UITraitDefinition.Type],
        handler: @escaping (TraitEnvironment, UITraitCollection) -> Void) -> any UITraitChangeRegistration
    func registerForTraitChanges(_ traits: [any UITraitDefinition.Type], target: Any,
                                 action: Selector) -> any UITraitChangeRegistration
    func registerForTraitChanges(_ traits: [any UITraitDefinition.Type],
                                 action: Selector) -> any UITraitChangeRegistration
    func unregisterForTraitChanges(_ registration: any UITraitChangeRegistration)
}

private func registration(_ token: Any) -> any UITraitChangeRegistration {
    unsafeBitCast(token as AnyObject, to: (any UITraitChangeRegistration).self)
}

// The handler- and action:-only spellings exist on UIViewController in shims/trait-storage already, so the
// witnesses here carry their own names. The registrations fire on any trait change.
extension UIViewController: UITraitChangeObservable {
    @_implements(UITraitChangeObservable, registerForTraitChanges(_:handler:))
    public func encoreObservableRegister<TraitEnvironment: UITraitEnvironment>(
        _ traits: [any UITraitDefinition.Type],
        handler: @escaping (TraitEnvironment, UITraitCollection) -> Void
    ) -> any UITraitChangeRegistration {
        registration(encoreRegister([]) { environment, previous in
            if let environment = environment as? TraitEnvironment { handler(environment, previous) }
        })
    }

    public func registerForTraitChanges(_ traits: [any UITraitDefinition.Type], target: Any,
                                        action: Selector) -> any UITraitChangeRegistration {
        registration(encoreRegister([], target: target, action: action))
    }

    @_implements(UITraitChangeObservable, registerForTraitChanges(_:action:))
    public func encoreObservableRegister(_ traits: [any UITraitDefinition.Type],
                                         action: Selector) -> any UITraitChangeRegistration {
        registration(encoreRegister([], target: self, action: action))
    }

    @_implements(UITraitChangeObservable, unregisterForTraitChanges(_:))
    public func encoreObservableUnregister(_ registration: any UITraitChangeRegistration) {
        encoreUnregister(registration)
    }
}

// MARK: - UITextItem

extension UITextItem {
    public enum Content {
        case link(URL)
        case textAttachment(NSTextAttachment)
        case tag(String)
    }

    public var content: Content {
        if contentType == 0, let link = link as URL? { return .link(link) }
        if contentType == 1, let textAttachment { return .textAttachment(textAttachment) }
        return .tag(tagIdentifier ?? "")
    }
}

extension UITextItemMenuConfiguration {
    public enum Preview {
        case `default`
        case view(UIView)
    }

    public convenience init(preview: Preview? = .default, menu: UIMenu) {
        let made: UITextItemMenuPreview?
        switch preview {
        case .default?: made = UITextItemMenuPreview(encoreDefault: ())
        case .view(let view)?: made = UITextItemMenuPreview(encoreView: view)
        case nil: made = nil
        }
        self.init(encorePreview: made, menu: menu)
    }
}

// MARK: - UIViewController transitions

extension UIViewControllerTransition {
    public static var crossDissolve: Self { encoreCrossDissolve() }

    public static func zoom(
        options: UIZoomTransitionOptions? = nil,
        sourceViewProvider: @escaping (UIZoomTransitionSourceViewProviderContext) -> UIView?
    ) -> Self {
        encoreZoom(options, provider: sourceViewProvider)
    }
}
