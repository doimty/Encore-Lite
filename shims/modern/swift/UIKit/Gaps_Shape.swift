// Overlay gaps (docs/modern/overlay-gaps.md): UIShape and the Swift hover effects of the iOS 17 UIKit overlay.
//
// iOS 16 has neither UIHoverStyle effects nor UIShape (the ObjC `UIShape` class of the 27 headers is refined for Swift as
// `__UIShape` and is not provided here). A phone has no pointer-hover effects, so every effect is a no-op marker
// object; shapes are kept as a description (`_path(in:)` lays it out in a rect) that callers which read the shape back can use.
import Foundation
import CoreGraphics

// MARK: - UIShape

@available(iOS 17.0, macCatalyst 17.0, *)
public struct UIShape: Equatable, CustomStringConvertible, CustomDebugStringConvertible {
    enum Kind: Equatable {
        case rect
        case capsule
        case circle
        case rounded(radius: CGFloat, curve: UICornerCurve, corners: UIRectCorner)
        case fixed(rect: CGRect, radius: CGFloat, curve: UICornerCurve, corners: UIRectCorner)
        case path(UIBezierPath)
    }

    var kind: Kind
    var insets: UIEdgeInsets

    init(kind: Kind, insets: UIEdgeInsets = .zero) {
        self.kind = kind
        self.insets = insets
    }

    public static var rect: UIShape { UIShape(kind: .rect) }
    public static var capsule: UIShape { UIShape(kind: .capsule) }
    public static var circle: UIShape { UIShape(kind: .circle) }

    public static func rect(cornerRadius: CGFloat, cornerCurve: UICornerCurve = .automatic, maskedCorners: UIRectCorner = .allCorners) -> UIShape {
        UIShape(kind: .rounded(radius: cornerRadius, curve: cornerCurve, corners: maskedCorners))
    }

    public static func fixedRect(_ rect: CGRect, cornerRadius: CGFloat = 0, cornerCurve: UICornerCurve = .automatic, maskedCorners: UIRectCorner = .allCorners) -> UIShape {
        UIShape(kind: .fixed(rect: rect, radius: cornerRadius, curve: cornerCurve, corners: maskedCorners))
    }

    public static func path(_ path: UIBezierPath) -> UIShape {
        UIShape(kind: .path(path))
    }

    public func inset(by insets: UIEdgeInsets) -> UIShape {
        var copy = self
        copy.insets = UIEdgeInsets(top: self.insets.top + insets.top, left: self.insets.left + insets.left,
                                   bottom: self.insets.bottom + insets.bottom, right: self.insets.right + insets.right)
        return copy
    }

    public func inset(by amount: CGFloat) -> UIShape {
        inset(by: UIEdgeInsets(top: amount, left: amount, bottom: amount, right: amount))
    }

    public static func == (a: UIShape, b: UIShape) -> Bool {
        a.kind == b.kind && a.insets.top == b.insets.top && a.insets.left == b.insets.left
            && a.insets.bottom == b.insets.bottom && a.insets.right == b.insets.right
    }

    /// The shape laid out in `rect` (the view's bounds): rectangle, rounded rectangle, capsule/circle or the fixed
    /// geometry, with the accumulated insets applied.
    public func _path(in rect: CGRect) -> UIBezierPath {
        let area = rect.inset(by: insets)
        switch kind {
        case .rect:
            return UIBezierPath(rect: area)
        case .capsule:
            return UIBezierPath(roundedRect: area, cornerRadius: min(area.width, area.height) / 2)
        case .circle:
            let side = min(area.width, area.height)
            return UIBezierPath(ovalIn: CGRect(x: area.midX - side / 2, y: area.midY - side / 2, width: side, height: side))
        case .rounded(let radius, _, let corners):
            return UIBezierPath(roundedRect: area, byRoundingCorners: corners, cornerRadii: CGSize(width: radius, height: radius))
        case .fixed(let fixed, let radius, _, let corners):
            return UIBezierPath(roundedRect: fixed.inset(by: insets), byRoundingCorners: corners,
                                cornerRadii: CGSize(width: radius, height: radius))
        case .path(let path):
            return path.copy() as? UIBezierPath ?? path
        }
    }

    public var description: String {
        switch kind {
        case .rect: return "rect"
        case .capsule: return "capsule"
        case .circle: return "circle"
        case .rounded(let radius, _, _): return "rect(cornerRadius: \(radius))"
        case .fixed(let rect, let radius, _, _): return "fixedRect(\(rect), cornerRadius: \(radius))"
        case .path: return "path"
        }
    }

    public var debugDescription: String { "UIShape(\(description), insets: \(insets))" }
}

// MARK: - Hover effects

@available(iOS 17.0, macCatalyst 17.0, *)
public struct _UIHoverEffectResolutionContext {}

@available(iOS 17.0, macCatalyst 17.0, *)
public protocol UIHoverEffect {
    func _resolve(in context: _UIHoverEffectResolutionContext) -> _UIResolvedHoverEffect
    func _makeBridgedEffect() -> any __UIHoverEffect
}

@available(iOS 17.0, macCatalyst 17.0, *)
public struct _UIResolvedHoverEffect: UIHoverEffect {
    public func _resolve(in context: _UIHoverEffectResolutionContext) -> _UIResolvedHoverEffect { self }
    public func _makeBridgedEffect() -> any __UIHoverEffect { EncoreMakeHoverEffect(0) }
}

@available(iOS 17.0, macCatalyst 17.0, *)
public struct UIHoverHighlightEffect: UIHoverEffect {
    public init() {}
    public func _resolve(in context: _UIHoverEffectResolutionContext) -> _UIResolvedHoverEffect { _UIResolvedHoverEffect() }
    public func _makeBridgedEffect() -> any __UIHoverEffect { EncoreMakeHoverEffect(1) }
}

@available(iOS 17.0, macCatalyst 17.0, *)
public struct UIHoverLiftEffect: UIHoverEffect {
    public init() {}
    public func _resolve(in context: _UIHoverEffectResolutionContext) -> _UIResolvedHoverEffect { _UIResolvedHoverEffect() }
    public func _makeBridgedEffect() -> any __UIHoverEffect { EncoreMakeHoverEffect(2) }
}

@available(iOS 17.0, macCatalyst 17.0, *)
public struct UIHoverAutomaticEffect: UIHoverEffect {
    public init() {}
    public func _resolve(in context: _UIHoverEffectResolutionContext) -> _UIResolvedHoverEffect { _UIResolvedHoverEffect() }
    public func _makeBridgedEffect() -> any __UIHoverEffect { EncoreMakeHoverEffect(3) }
}

@available(iOS 17.0, macCatalyst 17.0, *)
extension UIHoverEffect where Self == UIHoverHighlightEffect {
    public static var highlight: UIHoverHighlightEffect { UIHoverHighlightEffect() }
}

@available(iOS 17.0, macCatalyst 17.0, *)
extension UIHoverEffect where Self == UIHoverLiftEffect {
    public static var lift: UIHoverLiftEffect { UIHoverLiftEffect() }
}

@available(iOS 17.0, macCatalyst 17.0, *)
extension UIHoverEffect where Self == UIHoverAutomaticEffect {
    public static var automatic: UIHoverAutomaticEffect { UIHoverAutomaticEffect() }
}

// MARK: - UIHoverStyle

private let hoverShapeKey = controlsKey()

@available(iOS 17.0, macCatalyst 17.0, *)
extension UIHoverStyle {
    // UIHoverStyle (Scene_Classes.m) only remembers the effect object; the Swift shape is kept next to it so that
    // `shape` reads back what was set. Nothing renders hover effects on iOS 16.
    convenience public init<E: UIHoverEffect>(effect: E, shape: UIShape? = nil) {
        self.init(encoreEffect: effect._makeBridgedEffect())
        controlsSetStoredValue(self, hoverShapeKey, shape)
    }

    convenience public init(shape: UIShape? = nil) {
        self.init(encoreEffect: EncoreMakeHoverEffect(3))
        controlsSetStoredValue(self, hoverShapeKey, shape)
    }

    public var shape: UIShape? {
        get { controlsStoredValue(self, hoverShapeKey) }
        set { controlsSetStoredValue(self, hoverShapeKey, newValue) }
    }
}
