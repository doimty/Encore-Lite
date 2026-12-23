// Text.Layout is only reached from a TextRenderer's draw(layout:), which iOS 16 never calls. The types let an
// app's renderer and its conformances load; every collection is empty.
import SwiftUI

extension Text {
    @available(iOS 17.0, *)
    public struct Layout: RandomAccessCollection {
        public struct TypographicBounds: Equatable {
            public var origin: CGPoint = .zero
            public var width: CGFloat = 0
            public var ascent: CGFloat = 0
            public var descent: CGFloat = 0
            public var leading: CGFloat = 0
            public var rect: CGRect { CGRect(x: origin.x, y: origin.y - ascent, width: width, height: ascent + descent) }
        }

        public struct DrawingOptions: OptionSet {
            public let rawValue: UInt32
            public init(rawValue: UInt32) { self.rawValue = rawValue }
            public static var disablesSubpixelQuantization: DrawingOptions { DrawingOptions(rawValue: 1) }
        }

        public struct RunSlice {
            public var typographicBounds: TypographicBounds { TypographicBounds() }
        }

        public struct Run: RandomAccessCollection {
            let items: [RunSlice]
            public var startIndex: Int { 0 }
            public var endIndex: Int { items.count }
            public subscript(position: Int) -> RunSlice { items[position] }
        }

        public struct Line: RandomAccessCollection {
            let items: [Run]
            public var startIndex: Int { 0 }
            public var endIndex: Int { items.count }
            public subscript(position: Int) -> Run { items[position] }
        }

        let items: [Line]
        public var startIndex: Int { 0 }
        public var endIndex: Int { items.count }
        public subscript(position: Int) -> Line { items[position] }
    }
}

extension GraphicsContext {
    @available(iOS 17.0, *)
    public func draw(_ slice: Text.EncoreSwiftUIMissing::Layout.RunSlice, options: Text.EncoreSwiftUIMissing::Layout.DrawingOptions = .init()) {}
}

@available(iOS 17.0, *)
public struct TextProxy {
    public func sizeThatFits(_ proposal: ProposedViewSize) -> CGSize {
        proposal.replacingUnspecifiedDimensions(by: .zero)
    }
}
