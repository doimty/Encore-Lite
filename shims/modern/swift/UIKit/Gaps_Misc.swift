// Overlay gaps (docs/modern/overlay-gaps.md): UITextItem.Content, UIMenuBuilder.insertElements(afterCommand:) and
// UIApplication.isDefault(_:).
import Foundation
import ObjectiveC

// MARK: - UITextItem.Content (iOS 17)

@available(iOS 17.0, macCatalyst 17.0, *)
extension UITextItem {
    public enum Content {
        case link(URL)
        case textAttachment(NSTextAttachment)
        case tag(String)
    }

    // The ObjC properties of UITextItem are not imported while the deployment target is below iOS 17 (the class is
    // introduced in 17), so they are read with KVC. Scene_Classes.m builds link items; attachment and tag items can
    // only come from UIKit 27 itself.
    public var content: UITextItem.Content {
        let type = (value(forKey: "contentType") as? NSNumber)?.intValue ?? 0
        switch type {
        case 1:
            return .textAttachment((value(forKey: "textAttachment") as? NSTextAttachment) ?? NSTextAttachment())
        case 2:
            return .tag((value(forKey: "tagIdentifier") as? String) ?? "")
        default:
            return .link((value(forKey: "link") as? URL) ?? URL(fileURLWithPath: "/"))
        }
    }
}

// MARK: - UIMenuBuilder.insertElements(_:afterCommand:propertyList:) (iOS 26)

// iOS 16 menu builders can only address menus by identifier, so the command is looked up in the standard menus
// (and their submenus) and the elements are inserted behind it in the menu that contains it. When the command is
// not part of the menu bar the elements are not inserted.
private func menuBuilderFindParent(of action: Selector, propertyList: Any?, in menu: UIMenu) -> UIMenu? {
    for child in menu.children {
        if let command = child as? UICommand, command.action == action,
           propertyList == nil || (command.propertyList as? NSObject)?.isEqual(propertyList) == true {
            return menu
        }
        if let submenu = child as? UIMenu, let found = menuBuilderFindParent(of: action, propertyList: propertyList, in: submenu) {
            return found
        }
    }
    return nil
}

extension UIMenuBuilder {
    public func insertElements(_ insertedElements: [UIMenuElement], afterCommand siblingAction: Selector, propertyList siblingPropertyList: Any? = nil) {
        let roots: [UIMenu.Identifier] = [.application, .file, .edit, .view, .window, .help]
        for identifier in roots {
            guard let root = menu(for: identifier),
                  let parent = menuBuilderFindParent(of: siblingAction, propertyList: siblingPropertyList, in: root) else { continue }
            replaceChildren(ofMenu: parent.identifier) { children in
                var result = children
                let index = result.firstIndex { element in
                    guard let command = element as? UICommand, command.action == siblingAction else { return false }
                    return siblingPropertyList == nil || (command.propertyList as? NSObject)?.isEqual(siblingPropertyList) == true
                }
                result.insert(contentsOf: insertedElements, at: index.map { $0 + 1 } ?? result.count)
                return result
            }
            return
        }
    }
}

// MARK: - UIApplication.isDefault(_:) (iOS 18.2)

extension UIApplication {
    // `UIApplication.Category` (C name UIApplicationCategory, an NSInteger enum) is unavailable on Mac Catalyst in the
    // SDK this seam builds against, so the exact symbol is declared with its raw value. iOS 16 has no default
    // application settings and an app can never be the default browser: the answer is "not the default".
    @_silgen_name("$sSo13UIApplicationC5UIKitE9isDefaultySbSo0A8CategoryVKF")
    public func _encore_isDefault(_ category: Int) throws -> Bool {
        false
    }
}

// MARK: - UIZoomTransitionOptions.alignmentRectProvider (iOS 18)

// Kept for the app to read back; there is no zoom transition to align here (Scene_Classes.m).
// Boxed: bridging the closure itself to an object needs its type's metadata, which names a class iOS 16 lacks.
private var alignmentRectProviderKey: UInt8 = 0
@available(iOS 18.0, macCatalyst 18.0, *)
private final class AlignmentRectProviderBox {
    let provider: (UIViewController.Transition.ZoomOptions.AlignmentRectContext) -> CGRect?
    init(_ provider: @escaping (UIViewController.Transition.ZoomOptions.AlignmentRectContext) -> CGRect?) { self.provider = provider }
}
@available(iOS 18.0, macCatalyst 18.0, *)
extension UIViewController.Transition.ZoomOptions {
    public var alignmentRectProvider: ((UIViewController.Transition.ZoomOptions.AlignmentRectContext) -> CGRect?)? {
        get { (objc_getAssociatedObject(self, &alignmentRectProviderKey) as? AlignmentRectProviderBox)?.provider }
        set { objc_setAssociatedObject(self, &alignmentRectProviderKey, newValue.map(AlignmentRectProviderBox.init), .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
    }
}
