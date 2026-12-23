// CoreGraphics.Region (iOS 27 SPI): a set of points as a union of rectangles in scanline form.
// SwiftUICore imports only Region.init(rects:) (everything else is inlined from the frozen layout),
// so this file provides the frozen layout and that initializer.
//
// Layout (read from the iOS 27 CoreGraphics, verified by differential testing against its
// Region.init(rects:) on 450k random rectangle sets, see docs/modern/graphics-seam.md):
//   extent       bounding box (x lower, x upper, y lower, y upper); NaN in all four when empty
//   spanMinYs    y boundaries of the bands, plus the maximum y as the closing boundary
//   spanEnds     cumulative index into allSegments after each band (the closing band is empty)
//   allSegments  per band the sorted, merged x ranges as (lower, upper) pairs
// A region that is a single rectangle stores the extent only (all three arrays empty); consecutive
// bands with the same ranges are merged, bands without ranges are kept.
import Foundation

@frozen public struct Extent: Equatable, Hashable {
    @usableFromInline internal let coordinates: (x: (lower: CGFloat, upper: CGFloat), y: (lower: CGFloat, upper: CGFloat))

    @usableFromInline internal init(xLower: CGFloat, xUpper: CGFloat, yLower: CGFloat, yUpper: CGFloat) {
        coordinates = (x: (lower: xLower, upper: xUpper), y: (lower: yLower, upper: yUpper))
    }

    public static func == (a: Extent, b: Extent) -> Bool {
        a.coordinates.x.lower == b.coordinates.x.lower && a.coordinates.x.upper == b.coordinates.x.upper
            && a.coordinates.y.lower == b.coordinates.y.lower && a.coordinates.y.upper == b.coordinates.y.upper
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(coordinates.x.lower)
        hasher.combine(coordinates.x.upper)
        hasher.combine(coordinates.y.lower)
        hasher.combine(coordinates.y.upper)
    }
}

@frozen public struct Region {
    @usableFromInline internal var extent: Extent
    @usableFromInline internal var spanMinYs: ContiguousArray<CGFloat>
    @usableFromInline internal var spanEnds: ContiguousArray<UInt32>
    @usableFromInline internal var allSegments: ContiguousArray<CGFloat>

    @usableFromInline internal init(extent: Extent, spanMinYs: ContiguousArray<CGFloat>, spanEnds: ContiguousArray<UInt32>,
                                    allSegments: ContiguousArray<CGFloat>) {
        self.extent = extent
        self.spanMinYs = spanMinYs
        self.spanEnds = spanEnds
        self.allSegments = allSegments
    }

    /// The union of `rects`. Empty (zero width or height, NaN) rectangles contribute nothing.
    public init<A: Sequence>(rects: A) where A.Element == CGRect {
        self = Region.makeUnion(Array(rects))
    }

    @usableFromInline internal static func makeUnion(_ rects: [CGRect]) -> Region {
        var boxes: [RegionBox] = []
        for rect in rects {
            let x = Double(rect.origin.x), y = Double(rect.origin.y)
            let w = Double(rect.size.width), h = Double(rect.size.height)
            if x.isNaN || y.isNaN || w.isNaN || h.isNaN { continue }
            let endX: Double = x + w
            let endY: Double = y + h
            if endX.isNaN || endY.isNaN { continue }
            let box = RegionBox(x0: Swift.min(x, endX), x1: Swift.max(x, endX), y0: Swift.min(y, endY), y1: Swift.max(y, endY))
            if box.x0 == box.x1 || box.y0 == box.y1 { continue }
            boxes.append(box)
        }
        let nan = CGFloat.nan
        guard let first = boxes.first else {
            return Region(extent: Extent(xLower: nan, xUpper: nan, yLower: nan, yUpper: nan), spanMinYs: [], spanEnds: [], allSegments: [])
        }
        var minX = first.x0, maxX = first.x1, minY = first.y0, maxY = first.y1
        var boundaries = Set<Double>()
        for box in boxes {
            minX = Swift.min(minX, box.x0)
            maxX = Swift.max(maxX, box.x1)
            minY = Swift.min(minY, box.y0)
            maxY = Swift.max(maxY, box.y1)
            boundaries.insert(box.y0)
            boundaries.insert(box.y1)
        }
        let extent = Extent(xLower: CGFloat(minX), xUpper: CGFloat(maxX), yLower: CGFloat(minY), yUpper: CGFloat(maxY))

        // Bands between consecutive y boundaries, each with the merged x ranges of the boxes covering it.
        let sortedBoundaries = boundaries.sorted()
        var bandYs: [Double] = []
        var bandRanges: [[Double]] = []
        for i in 0..<(sortedBoundaries.count - 1) {
            let lower = sortedBoundaries[i], upper = sortedBoundaries[i + 1]
            let covering = boxes.filter { $0.y0 <= lower && $0.y1 >= upper }.sorted { $0.x0 < $1.x0 }
            var ranges: [Double] = []
            for box in covering {
                if let last = ranges.last, box.x0 <= last {
                    if box.x1 > last { ranges[ranges.count - 1] = box.x1 }
                } else {
                    ranges.append(box.x0)
                    ranges.append(box.x1)
                }
            }
            if let previous = bandRanges.last, previous == ranges { continue }
            bandYs.append(lower)
            bandRanges.append(ranges)
        }
        // A single rectangle is just its extent.
        if bandRanges.count == 1 && bandRanges[0].count == 2 {
            return Region(extent: extent, spanMinYs: [], spanEnds: [], allSegments: [])
        }

        var spanMinYs = ContiguousArray<CGFloat>()
        var spanEnds = ContiguousArray<UInt32>()
        var allSegments = ContiguousArray<CGFloat>()
        var end: UInt32 = 0
        for index in 0..<bandYs.count {
            spanMinYs.append(CGFloat(bandYs[index]))
            for value in bandRanges[index] { allSegments.append(CGFloat(value)) }
            end += UInt32(bandRanges[index].count)
            spanEnds.append(end)
        }
        spanMinYs.append(CGFloat(maxY))
        spanEnds.append(end)
        return Region(extent: extent, spanMinYs: spanMinYs, spanEnds: spanEnds, allSegments: allSegments)
    }
}

private struct RegionBox {
    var x0: Double, x1: Double, y0: Double, y1: Double
}
