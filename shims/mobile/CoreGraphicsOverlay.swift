// CoreGraphics and UIKit Swift-overlay members that newer SDKs call by new symbol names.
//
// The iOS 17+ overlays re-mangle the Swift conveniences on Core Graphics types
// (`CGMutablePath.move(to:transform:)` and friends), so an app built with them imports
// symbols iOS 16's overlay does not export even though the C functions behind them are
// there. Each stand-in keeps Apple's symbol name via @_silgen_name and calls the C API.
import CoreGraphics
import Foundation
import UIKit

// The Swift names are unavailable in the SDK overlay, so bind the C functions directly.
@_silgen_name("CGPathMoveToPoint") private func cMove(_ path: CGMutablePath, _ t: UnsafePointer<CGAffineTransform>?, _ x: CGFloat, _ y: CGFloat)
@_silgen_name("CGPathAddLineToPoint") private func cLine(_ path: CGMutablePath, _ t: UnsafePointer<CGAffineTransform>?, _ x: CGFloat, _ y: CGFloat)
@_silgen_name("CGPathAddRect") private func cRect(_ path: CGMutablePath, _ t: UnsafePointer<CGAffineTransform>?, _ rect: CGRect)
@_silgen_name("CGPathAddCurveToPoint") private func cCurve(_ path: CGMutablePath, _ t: UnsafePointer<CGAffineTransform>?, _ x1: CGFloat, _ y1: CGFloat, _ x2: CGFloat, _ y2: CGFloat, _ x: CGFloat, _ y: CGFloat)
@_silgen_name("CGPathAddPath") private func cPath(_ path: CGMutablePath, _ t: UnsafePointer<CGAffineTransform>?, _ other: CGPath)
@_silgen_name("CGContextSetLineDash") private func cDash(_ c: CGContext, _ phase: CGFloat, _ lengths: UnsafePointer<CGFloat>?, _ count: Int)
@_silgen_name("CGContextClip") private func cClip(_ c: CGContext)
@_silgen_name("CGContextEOClip") private func cEOClip(_ c: CGContext)
@_silgen_name("CGContextDrawTiledImage") private func cTiled(_ c: CGContext, _ rect: CGRect, _ image: CGImage)
@_silgen_name("CGContextDrawImage") private func cDraw(_ c: CGContext, _ rect: CGRect, _ image: CGImage)
@_silgen_name("CGColorGetComponents") private func cComponents(_ c: CGColor) -> UnsafePointer<CGFloat>?
@_silgen_name("CGColorGetNumberOfComponents") private func cCount(_ c: CGColor) -> Int

extension CGMutablePath {
    @_silgen_name("$sSo16CGMutablePathRefa12CoreGraphicsE4move2to9transformySo7CGPointV_So17CGAffineTransformVtF")
    public func _encoreMove(to point: CGPoint, transform: CGAffineTransform) {
        var t = transform
        cMove(self, &t, point.x, point.y)
    }

    @_silgen_name("$sSo16CGMutablePathRefa12CoreGraphicsE7addLine2to9transformySo7CGPointV_So17CGAffineTransformVtF")
    public func _encoreAddLine(to point: CGPoint, transform: CGAffineTransform) {
        var t = transform
        cLine(self, &t, point.x, point.y)
    }

    @_silgen_name("$sSo16CGMutablePathRefa12CoreGraphicsE7addRect_9transformySo6CGRectV_So17CGAffineTransformVtF")
    public func _encoreAddRect(_ rect: CGRect, transform: CGAffineTransform) {
        var t = transform
        cRect(self, &t, rect)
    }

    @_silgen_name("$sSo16CGMutablePathRefa12CoreGraphicsE8addCurve2to8control18control29transformySo7CGPointV_A2JSo17CGAffineTransformVtF")
    public func _encoreAddCurve(to end: CGPoint, control1: CGPoint, control2: CGPoint, transform: CGAffineTransform) {
        var t = transform
        cCurve(self, &t, control1.x, control1.y, control2.x, control2.y, end.x, end.y)
    }

    @_silgen_name("$sSo16CGMutablePathRefa12CoreGraphicsE03addB0_9transformySo06CGPathC0a_So17CGAffineTransformVtF")
    public func _encoreAddPath(_ path: CGPath, transform: CGAffineTransform) {
        var t = transform
        cPath(self, &t, path)
    }
}

// `CGPathFillRule` is a Swift enum in the newer overlay; its metadata and case
// constructors are exported under Apple's names through shims/mobile/aliases.txt.
public enum EncoreCGPathFillRule: Int {
    case winding
    case evenOdd
}

extension CGContext {
    @_silgen_name("$sSo12CGContextRefa12CoreGraphicsE11setLineDash5phase7lengthsyAC7CGFloatV_SayAHGtF")
    public func _encoreSetLineDash(phase: CGFloat, lengths: [CGFloat]) {
        lengths.withUnsafeBufferPointer { cDash(self, phase, $0.baseAddress, $0.count) }
    }

    @_silgen_name("$sSo12CGContextRefa12CoreGraphicsE4clip5usingyAC14CGPathFillRuleO_tF")
    public func _encoreClip(using rule: EncoreCGPathFillRule) {
        if rule == .evenOdd { cEOClip(self) } else { cClip(self) }
    }

    @_silgen_name("$sSo12CGContextRefa12CoreGraphicsE4draw_2in8byTilingySo07CGImageB0a_So6CGRectVSbtF")
    public func _encoreDraw(_ image: CGImage, in rect: CGRect, byTiling: Bool) {
        if byTiling { cTiled(self, rect, image) } else { cDraw(self, rect, image) }
    }
}

extension CGColor {
    @_silgen_name("$sSo10CGColorRefa12CoreGraphicsE10componentsSayAC7CGFloatVGSgvg")
    public func _encoreComponents() -> [CGFloat]? {
        guard let pointer = cComponents(self) else { return nil }
        return Array(UnsafeBufferPointer(start: pointer, count: cCount(self)))
    }
}

extension UIContentSizeCategory {
    @_silgen_name("$sSo21UIContentSizeCategorya5UIKitE015isAccessibilityC0Sbvg")
    public func _encoreIsAccessibilityCategory() -> Bool {
        rawValue.hasPrefix("UICTContentSizeCategoryAccessibility")
    }
}
