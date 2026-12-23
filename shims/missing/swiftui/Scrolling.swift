// ScrollPosition, ScrollTarget and custom ScrollTargetBehavior conformances on iOS 16.
// Programmatic scrolling drives the backing UIScrollView; custom snapping behaviours are never consulted.
import SwiftUI
import UIKit

@available(iOS 17.0, *)
public struct ScrollPosition: Equatable, @unchecked Sendable {
    var edgeValue: Edge?
    var pointValue: CGPoint?
    var request: UInt

    public init<ID: Hashable & Sendable>(idType: ID.Type = Never.self, edge: Edge) {
        edgeValue = edge
        pointValue = nil
        request = 0
    }

    public var edge: Edge? { edgeValue }
    public var point: CGPoint? { pointValue }

    public mutating func scrollTo(edge: Edge) {
        edgeValue = edge
        pointValue = nil
        request &+= 1
    }

    public static func == (lhs: ScrollPosition, rhs: ScrollPosition) -> Bool {
        lhs.edgeValue == rhs.edgeValue && lhs.pointValue == rhs.pointValue && lhs.request == rhs.request
    }
}

@available(iOS 17.0, *)
public struct ScrollTarget {
    public var rect: CGRect
    public var anchor: UnitPoint?
}

@available(iOS 17.0, *)
public struct ScrollTargetBehaviorContext {
    public var originalTarget: ScrollTarget
    public var velocity: CGVector
    public var contentSize: CGSize
    public var containerSize: CGSize
    public var axes: Axis.Set
}

@available(iOS 17.0, *)
public struct _ScrollTargetBehaviorEnvironmentContext {}

@available(iOS 17.0, *)
public protocol ScrollTargetBehavior {
    func updateTarget(_ target: inout ScrollTarget, context: ScrollTargetBehaviorContext)
    static func _makeInputs(_ behavior: _GraphValue<Self>, inputs: inout _ViewInputs)
    func _updateEnvironment(_ env: inout EnvironmentValues, context: _ScrollTargetBehaviorEnvironmentContext)
}

@available(iOS 17.0, *)
extension ScrollTargetBehavior {
    public static func _makeInputs(_ behavior: _GraphValue<Self>, inputs: inout _ViewInputs) {}
    public func _updateEnvironment(_ env: inout EnvironmentValues, context: _ScrollTargetBehaviorEnvironmentContext) {}
}

@available(iOS 17.0, *)
private final class EncorePositionView: UIView {
    var position: ScrollPosition?
    private var applied: ScrollPosition?

    func apply(_ next: ScrollPosition, animated: Bool) {
        position = next
        DispatchQueue.main.async { [weak self] in self?.scroll(animated: animated) }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil { DispatchQueue.main.async { [weak self] in self?.scroll(animated: false) } }
    }

    // The modifier sits behind the scroll view it describes: take the nearest one that overlaps.
    private func findScrollView() -> UIScrollView? {
        let region = convert(bounds, to: nil)
        var node: UIView? = superview
        while let view = node {
            if let scroll = view as? UIScrollView { return scroll }
            var queue = view.subviews
            var best: (UIScrollView, CGFloat)?
            while !queue.isEmpty {
                let child = queue.removeFirst()
                if let scroll = child as? UIScrollView, !(child is UITextView) {
                    let overlap = region.intersection(scroll.convert(scroll.bounds, to: nil))
                    let area = overlap.width * overlap.height
                    if area > (best?.1 ?? 0) { best = (scroll, area) }
                } else {
                    queue.append(contentsOf: child.subviews)
                }
            }
            if let best { return best.0 }
            node = view.superview
        }
        return nil
    }

    private func scroll(animated: Bool) {
        guard window != nil, let position, position != applied, let scroll = findScrollView() else { return }
        let first = applied == nil
        applied = position
        let inset = scroll.adjustedContentInset
        var offset = scroll.contentOffset
        let low = CGPoint(x: -inset.left, y: -inset.top)
        let high = CGPoint(x: max(low.x, scroll.contentSize.width - scroll.bounds.width + inset.right),
                           y: max(low.y, scroll.contentSize.height - scroll.bounds.height + inset.bottom))
        let rtl = scroll.effectiveUserInterfaceLayoutDirection == .rightToLeft
        if let point = position.pointValue {
            offset = CGPoint(x: min(max(point.x, low.x), high.x), y: min(max(point.y, low.y), high.y))
        } else if let edge = position.edgeValue {
            switch edge {
            case .top: offset.y = low.y
            case .bottom: offset.y = high.y
            case .leading: offset.x = rtl ? high.x : low.x
            case .trailing: offset.x = rtl ? low.x : high.x
            }
        }
        scroll.setContentOffset(offset, animated: animated && !first)
    }
}

@available(iOS 17.0, *)
private struct EncorePositionProbe: UIViewRepresentable {
    let position: ScrollPosition
    func makeUIView(context: Context) -> EncorePositionView {
        let view = EncorePositionView()
        view.isUserInteractionEnabled = false
        return view
    }
    func updateUIView(_ view: EncorePositionView, context: Context) {
        view.apply(position, animated: context.transaction.animation != nil)
    }
}

extension View {
    @available(iOS 17.0, *)
    public func scrollPosition(_ position: Binding<ScrollPosition>, anchor: UnitPoint? = nil) -> some View {
        background(EncorePositionProbe(position: position.wrappedValue))
    }
}

// ScrollGeometry's public memberwise initializer. The type lives in shims/subviews/ScrollGeometry.swift and is
// resilient, so clients take it indirectly: this struct repeats its stored properties in order.
public struct EncoreScrollGeometryStorage {
    let contentOffset: CGPoint
    let contentSize: CGSize
    let insets: EdgeInsets
    let containerSize: CGSize
}

@_silgen_name("$s7SwiftUI14ScrollGeometryV13contentOffset0E4Size0E6Insets09containerG0ACSo7CGPointV_So6CGSizeVAA04EdgeH0VAKtcfC")
public func encoreScrollGeometryMake(_ contentOffset: CGPoint, _ contentSize: CGSize, _ contentInsets: EdgeInsets,
                                     _ containerSize: CGSize) -> EncoreScrollGeometryStorage {
    EncoreScrollGeometryStorage(contentOffset: contentOffset, contentSize: contentSize, insets: contentInsets,
                                containerSize: containerSize)
}
