// Module CoreGraphics: the parts of the iOS 27 CoreGraphics Swift overlay that iOS 16's
// libswiftCoreGraphics does not export (CGMutablePath.addQuadCurve, CGContext.addArc/fillPath(using:),
// CGPath.componentsSeparated, CGPathFillRule, CGAffineTransform ==, and the conformance descriptors
// of CGPoint/CGRect/CGSize/CGVector/CGAffineTransform).
// Public API as in the iOS 27 CoreGraphics .swiftinterface.
//
// Build note: compiled as module CoreGraphics, so the C module CoreGraphics (CGColor, CGMutablePath)
// is only visible with -Xfrontend -import-underlying-module.
import Foundation

// shims/mobile/CoreGraphicsOverlay.swift already provides move(to:transform:), addLine(to:transform:),
// addCurve(to:control1:control2:transform:), CGColor.components and CGContext.draw(_:in:byTiling:) under
// the iOS 27 symbol names; only the quad-curve variant is added here.
extension CGMutablePath {
    public func addQuadCurve(to end: CGPoint, control: CGPoint, transform: CGAffineTransform = CGAffineTransformIdentity) {
        var t = transform
        __addQuadCurve(transform: &t, cpx: control.x, cpy: control.y, endingAtX: end.x, y: end.y)
    }
}

extension CGAffineTransform: @retroactive Equatable {
    public static func == (lhs: CGAffineTransform, rhs: CGAffineTransform) -> Bool {
        lhs.a == rhs.a && lhs.b == rhs.b && lhs.c == rhs.c && lhs.d == rhs.d && lhs.tx == rhs.tx && lhs.ty == rhs.ty
    }
}

extension CGPoint: @retroactive Equatable {
    @_transparent public static func == (lhs: CGPoint, rhs: CGPoint) -> Bool {
        lhs.x == rhs.x && lhs.y == rhs.y
    }
}

extension CGPoint {
    @_alwaysEmitIntoClient public func hash(into hasher: inout Hasher) {
        hasher.combine(x)
        hasher.combine(y)
    }
    @_alwaysEmitIntoClient public var hashValue: Int {
        var hasher = Hasher()
        hash(into: &hasher)
        return hasher.finalize()
    }
}

extension CGPoint: @retroactive Hashable {}

extension CGSize: @retroactive Equatable {
    @_transparent public static func == (lhs: CGSize, rhs: CGSize) -> Bool {
        lhs.width == rhs.width && lhs.height == rhs.height
    }
}

// CGSize encodes as the unkeyed pair [width, height].
extension CGSize: @retroactive Codable {
    public init(from decoder: any Decoder) throws {
        var container = try decoder.unkeyedContainer()
        let width = try container.decode(CGFloat.self)
        let height = try container.decode(CGFloat.self)
        self.init(width: width, height: height)
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.unkeyedContainer()
        try container.encode(width)
        try container.encode(height)
    }
}

extension CGRect: @retroactive Equatable {
    @_transparent public static func == (lhs: CGRect, rhs: CGRect) -> Bool {
        CGRectEqualToRect(lhs, rhs)
    }
}

extension CGRect {
    @_alwaysEmitIntoClient public func hash(into hasher: inout Hasher) {
        let standard = CGRectStandardize(self)
        hasher.combine(standard.origin.x)
        hasher.combine(standard.origin.y)
        hasher.combine(standard.size.width)
        hasher.combine(standard.size.height)
    }
    @_alwaysEmitIntoClient public var hashValue: Int {
        var hasher = Hasher()
        hash(into: &hasher)
        return hasher.finalize()
    }
}

extension CGRect: @retroactive Hashable {}

// MARK: Fill rule, context and path helpers of the iOS 27 overlay

public enum CGPathFillRule: Int {
    case winding
    case evenOdd
}

extension CGPathFillRule: Equatable {}
extension CGPathFillRule: Hashable {}

extension CGContext {
    public func addArc(center: CGPoint, radius: CGFloat, startAngle: CGFloat, endAngle: CGFloat, clockwise: Bool) {
        __addArc(centerX: center.x, y: center.y, radius: radius, startAngle: startAngle, endAngle: endAngle, clockwise: clockwise ? 1 : 0)
    }

    public func fillPath(using rule: CGPathFillRule = .winding) {
        switch rule {
        case .winding: __fillPath()
        case .evenOdd: __eoFillPath()
        }
    }
}

extension CGPath {
    public func componentsSeparated(using rule: CGPathFillRule = .winding) -> [CGPath] {
        guard let components = __componentsSeparated(eoFill: rule == .evenOdd) else { return [] }
        return (components as [AnyObject]).map { $0 as! CGPath }
    }
}

extension CGVector: @retroactive Equatable {
    @_transparent public static func == (lhs: CGVector, rhs: CGVector) -> Bool {
        lhs.dx == rhs.dx && lhs.dy == rhs.dy
    }
}

// Codable as in the CoreGraphics overlay: unkeyed containers.
extension CGPoint: @retroactive Codable {
    public init(from decoder: any Decoder) throws {
        var container = try decoder.unkeyedContainer()
        let x = try container.decode(CGFloat.self)
        let y = try container.decode(CGFloat.self)
        self.init(x: x, y: y)
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.unkeyedContainer()
        try container.encode(x)
        try container.encode(y)
    }
}

extension CGRect: @retroactive Codable {
    public init(from decoder: any Decoder) throws {
        var container = try decoder.unkeyedContainer()
        let origin = try container.decode(CGPoint.self)
        let size = try container.decode(CGSize.self)
        self.init(origin: origin, size: size)
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.unkeyedContainer()
        try container.encode(origin)
        try container.encode(size)
    }
}

extension CGAffineTransform: @retroactive Codable {
    public init(from decoder: any Decoder) throws {
        var container = try decoder.unkeyedContainer()
        let a = try container.decode(CGFloat.self)
        let b = try container.decode(CGFloat.self)
        let c = try container.decode(CGFloat.self)
        let d = try container.decode(CGFloat.self)
        let tx = try container.decode(CGFloat.self)
        let ty = try container.decode(CGFloat.self)
        self.init(a: a, b: b, c: c, d: d, tx: tx, ty: ty)
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.unkeyedContainer()
        try container.encode(a)
        try container.encode(b)
        try container.encode(c)
        try container.encode(d)
        try container.encode(tx)
        try container.encode(ty)
    }
}
