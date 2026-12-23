// CoreGraphics.Region as a collection of rectangles, plus the other Region API SwiftUI imports
// (init(_: CGRect), ==, apply(_:), Codable). Element type as in iOS 27: (x: Range<CGFloat>, y: Range<CGFloat>),
// rectangles of the scanline form, top to bottom and left to right; a single-rectangle region has
// one element (its extent), an empty region none.
import Foundation

extension Region {
    public typealias Element = (x: Range<CGFloat>, y: Range<CGFloat>)

    public struct Index: Comparable {
        @usableFromInline internal var spanIndex: Int
        @usableFromInline internal var segmentIndex: Int

        @usableFromInline internal init(spanIndex: Int, segmentIndex: Int) {
            self.spanIndex = spanIndex
            self.segmentIndex = segmentIndex
        }

        public static func == (a: Index, b: Index) -> Bool { a.spanIndex == b.spanIndex && a.segmentIndex == b.segmentIndex }

        public static func < (a: Index, b: Index) -> Bool {
            a.spanIndex != b.spanIndex ? a.spanIndex < b.spanIndex : a.segmentIndex < b.segmentIndex
        }
    }

    public init(_ rect: CGRect) {
        self = Region.makeUnion([rect])
    }

    /// Transforms the region. Scale and translation (any sign) map exactly; with rotation or shear
    /// each rectangle is replaced by the bounds of its image.
    public mutating func apply(_ transform: CGAffineTransform) {
        var rects: [CGRect] = []
        for element in self {
            let rect = CGRect(origin: CGPoint(x: element.x.lowerBound, y: element.y.lowerBound),
                              size: CGSize(width: element.x.upperBound - element.x.lowerBound,
                                           height: element.y.upperBound - element.y.lowerBound))
            rects.append(CGRectApplyAffineTransform(rect, transform))
        }
        self = Region.makeUnion(rects)
    }

    // MARK: Layout helpers

    @usableFromInline internal var _isEmptyRegion: Bool { extent.coordinates.x.lower.isNaN }
    @usableFromInline internal var _isSingleRect: Bool { spanMinYs.isEmpty && !_isEmptyRegion }
    /// Number of bands (excluding the closing boundary).
    @usableFromInline internal var _bandCount: Int { _isSingleRect ? 1 : Swift.max(spanMinYs.count - 1, 0) }

    @usableFromInline internal func _segmentRange(_ band: Int) -> Range<Int> {
        if _isSingleRect { return 0..<2 }
        let start = band == 0 ? 0 : Int(spanEnds[band - 1])
        return start..<Int(spanEnds[band])
    }

    @usableFromInline internal func _xValue(_ index: Int) -> CGFloat {
        _isSingleRect ? (index == 0 ? extent.coordinates.x.lower : extent.coordinates.x.upper) : allSegments[index]
    }

    @usableFromInline internal func _yRange(_ band: Int) -> Range<CGFloat> {
        if _isSingleRect { return extent.coordinates.y.lower..<extent.coordinates.y.upper }
        return spanMinYs[band]..<spanMinYs[band + 1]
    }

    @usableFromInline internal func _firstIndex(fromBand first: Int) -> Index {
        var band = first
        while band < _bandCount {
            let range = _segmentRange(band)
            if !range.isEmpty { return Index(spanIndex: band, segmentIndex: range.lowerBound) }
            band += 1
        }
        return Index(spanIndex: _bandCount, segmentIndex: 0)
    }
}

extension Region: Equatable {
    public static func == (a: Region, b: Region) -> Bool {
        if a._isEmptyRegion || b._isEmptyRegion { return a._isEmptyRegion && b._isEmptyRegion }
        return a.extent == b.extent && a.spanMinYs == b.spanMinYs && a.spanEnds == b.spanEnds && a.allSegments == b.allSegments
    }
}

extension Region: BidirectionalCollection {
    public var startIndex: Index { _isEmptyRegion ? Index(spanIndex: 0, segmentIndex: 0) : _firstIndex(fromBand: 0) }
    public var endIndex: Index { Index(spanIndex: _bandCount, segmentIndex: 0) }

    public subscript(position: Index) -> Element {
        let lower = _xValue(position.segmentIndex), upper = _xValue(position.segmentIndex + 1)
        return (x: lower..<upper, y: _yRange(position.spanIndex))
    }

    public func index(after i: Index) -> Index {
        let range = _segmentRange(i.spanIndex)
        let next = i.segmentIndex + 2
        if next < range.upperBound { return Index(spanIndex: i.spanIndex, segmentIndex: next) }
        return _firstIndex(fromBand: i.spanIndex + 1)
    }

    public func index(before i: Index) -> Index {
        var band = i.spanIndex
        var segment = i.segmentIndex
        if band < _bandCount, segment - 2 >= _segmentRange(band).lowerBound {
            return Index(spanIndex: band, segmentIndex: segment - 2)
        }
        band -= 1
        while band >= 0 {
            let range = _segmentRange(band)
            segment = range.upperBound - 2
            if segment >= range.lowerBound { return Index(spanIndex: band, segmentIndex: segment) }
            band -= 1
        }
        return startIndex
    }

    public var isEmpty: Bool { _isEmptyRegion }
}

// Coded as the array of rectangles, each as {"x": [lower, upper], "y": [lower, upper]}.
extension Region: Codable {
    private enum EncodingKeys: String, CodingKey { case x, y }
    private enum DecodingKeys: String, CodingKey { case x, y }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.unkeyedContainer()
        for element in self {
            var item = container.nestedContainer(keyedBy: EncodingKeys.self)
            try item.encode([element.x.lowerBound, element.x.upperBound], forKey: .x)
            try item.encode([element.y.lowerBound, element.y.upperBound], forKey: .y)
        }
    }

    public init(from decoder: any Decoder) throws {
        var container = try decoder.unkeyedContainer()
        var rects: [CGRect] = []
        while !container.isAtEnd {
            let item = try container.nestedContainer(keyedBy: DecodingKeys.self)
            let x = try item.decode([CGFloat].self, forKey: .x)
            let y = try item.decode([CGFloat].self, forKey: .y)
            guard x.count == 2, y.count == 2 else {
                throw DecodingError.dataCorrupted(.init(codingPath: container.codingPath, debugDescription: "Region element needs two bounds per axis"))
            }
            rects.append(CGRect(origin: CGPoint(x: x[0], y: y[0]), size: CGSize(width: x[1] - x[0], height: y[1] - y[0])))
        }
        self = Region.makeUnion(rects)
    }
}
