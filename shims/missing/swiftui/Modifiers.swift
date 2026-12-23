// View modifiers, gestures, statics and protocol default implementations newer than iOS 16.
import SwiftUI
import UIKit

// MARK: - Popovers and search

// In a compact width, iOS 16 shows every popover as a sheet, so that is what is presented here: the SDK only
// offers this library `popover` through an inlined form that calls popoverCore itself. The arrow edges and
// detachability have no meaning for a sheet.
extension View {
    @available(iOS 17.0, *)
    public func popoverCore<Content: View>(isPresented: Binding<Bool>, attachmentAnchor: PopoverAttachmentAnchor,
                                           arrowEdges: Edge.Set?, isDetachable: Bool,
                                           @ViewBuilder content: @escaping () -> Content) -> some View {
        sheet(isPresented: isPresented, content: content)
    }

    @available(iOS 17.0, *)
    public func popoverCore<Item: Identifiable, Content: View>(item: Binding<Item?>,
                                                               attachmentAnchor: PopoverAttachmentAnchor,
                                                               arrowEdges: Edge.Set?,
                                                               @ViewBuilder content: @escaping (Item) -> Content) -> some View {
        sheet(item: item, content: content)
    }

    // The Text? form of this modifier is already in the compatibility library; this is the string overload.
    @available(iOS 17.0, *)
    public func searchable<S: StringProtocol>(text: Binding<String>, isPresented: Binding<Bool>,
                                              placement: SearchFieldPlacement = .automatic, prompt: S) -> some View {
        searchable(text: text, isPresented: isPresented, placement: placement, prompt: Text(prompt) as Text?)
    }

    @available(iOS 17.0, *)
    public func searchPresentationToolbarBehavior(_ behavior: SearchPresentationToolbarBehavior) -> some View { self }
}

@available(iOS 17.0, *)
public struct SearchPresentationToolbarBehavior {
    let avoidsHiding: Bool
    public static var avoidHidingContent: SearchPresentationToolbarBehavior { Self(avoidsHiding: true) }
}

// MARK: - Toolbar

// ToolbarContentBuilder wraps content behind `if #available` in this. A generic ToolbarContent cannot be erased
// on iOS 16, so the items' placements and views are read out of it and rebuilt.
@available(iOS 17.0, *)
final class EncoreToolbarItems {
    struct Item {
        let placement: ToolbarItemPlacement
        let view: AnyView
    }
    let items: [Item]
    init(_ items: [Item]) { self.items = items }
}

// Apple's is frozen with a single class reference, and clients copy it on that assumption.
@available(iOS 17.0, *)
@frozen public struct LimitedAvailabilityToolbarContent: ToolbarContent {
    @usableFromInline let storage: AnyObject

    public init<Content: ToolbarContent>(erasing content: Content) {
        var found: [EncoreToolbarItems.Item] = []
        Self.collect(content, into: &found, depth: 0)
        storage = EncoreToolbarItems(found)
    }

    private static func collect(_ value: Any, into items: inout [EncoreToolbarItems.Item], depth: Int) {
        guard depth < 8 else { return }
        let children = Array(Mirror(reflecting: value).children)
        if String(describing: type(of: value)).hasPrefix("ToolbarItem") {
            let placement = children.lazy.compactMap { $0.value as? ToolbarItemPlacement }.first ?? .automatic
            if let view = children.lazy.compactMap({ $0.value as? any View }).first {
                items.append(EncoreToolbarItems.Item(placement: placement, view: AnyView(view)))
                return
            }
        }
        for child in children { collect(child.value, into: &items, depth: depth + 1) }
    }

    @ToolbarContentBuilder public var body: some ToolbarContent {
        let items = (storage as! EncoreToolbarItems).items
        if items.count > 0 { ToolbarItem(placement: items[0].placement) { items[0].view } }
        if items.count > 1 { ToolbarItem(placement: items[1].placement) { items[1].view } }
        if items.count > 2 { ToolbarItem(placement: items[2].placement) { items[2].view } }
        if items.count > 3 { ToolbarItem(placement: items[3].placement) { items[3].view } }
    }
}

// MARK: - Magnify gesture

@available(iOS 17.0, *)
public struct MagnifyGesture: Gesture {
    public struct Value: Equatable {
        public var time: Date
        public var magnification: CGFloat
        public var velocity: CGFloat
        public var startAnchor: UnitPoint
        public var startLocation: CGPoint
    }

    public var minimumScaleDelta: CGFloat
    public init(minimumScaleDelta: CGFloat = 0.01) { self.minimumScaleDelta = minimumScaleDelta }

    // iOS 16's gesture reports only the scale: the anchor is the centre.
    public var body: _MapGesture<MagnificationGesture, Value> {
        MagnificationGesture(minimumScaleDelta: minimumScaleDelta).map {
            Value(time: Date(), magnification: $0, velocity: 0, startAnchor: .center, startLocation: .zero)
        }
    }
}

// MARK: - Statics

extension AccessibilityTraits {
    // iOS 16 has no tab bar trait.
    @available(iOS 17.0, *)
    public static var isTabBar: AccessibilityTraits { [] }
}

extension RedactionReasons {
    @available(iOS 17.0, *)
    public static var invalidated: RedactionReasons { RedactionReasons(rawValue: 4) }
}

// MARK: - Default implementations of requirements iOS 16's protocols do not have

// Apps' conformances point at these, but iOS 16 never calls them: the requirement itself is absent.
extension UIViewRepresentable {
    @available(iOS 17.0, *)
    public static func _layoutOptions(_ provider: UIViewType) -> _PlatformViewRepresentableLayoutOptions { [] }
}

extension UIViewControllerRepresentable {
    @available(iOS 17.0, *)
    public static func _layoutOptions(_ provider: UIViewControllerType) -> _PlatformViewRepresentableLayoutOptions { [] }
}

private struct EncoreEmptyRoot<Root> {}

extension Layout {
    var encoreNothing: EmptyView { EmptyView() }

    @available(iOS 17.0, *)
    public static func _makeLayoutView(root: _GraphValue<Self>, inputs: _ViewInputs,
                                       body: (_Graph, _ViewInputs) -> _ViewListOutputs) -> _ViewOutputs {
        EmptyView._makeView(view: root[\.encoreNothing], inputs: inputs)
    }
}

extension Shape {
    var encoreUnused: Void { () }
}
