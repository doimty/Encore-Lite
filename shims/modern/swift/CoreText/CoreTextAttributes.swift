// Module CoreText: the Swift overlay of iOS 27 CoreText on iOS 16 (AttributedString line height and
// text alignment, the CoreTextAttributes scope). Public API as in the iOS 27 CoreText
// .swiftinterface; the layouts match the iOS 27 images (LineHeight is a 9 byte value, a CGFloat plus
// a case tag 0 multiple, 1 leading, 2 exact, 3 variable, which CTLineHeightToNSParagraphStyle-
// BaselineInterval in graphics/CoreTextModern.m reads).
import Foundation

extension AttributedString {
    public struct LineHeight: Codable, Hashable, Sendable {
        enum BaselineIntervalStorage: Codable, Hashable, Sendable {
            case multiple(factor: CGFloat)
            case leading(increase: CGFloat)
            case exact(points: CGFloat)
            case variable
        }

        var baselineInterval: BaselineIntervalStorage

        init(baselineInterval: BaselineIntervalStorage) {
            self.baselineInterval = baselineInterval
        }

        /// Line height that follows the glyphs on each line.
        public static var variable: LineHeight { LineHeight(baselineInterval: .variable) }
        /// The font's normal line height (1.2 times the font's design line height).
        public static var normal: LineHeight { LineHeight(baselineInterval: .multiple(factor: 1.2)) }
        public static var tight: LineHeight { LineHeight(baselineInterval: .multiple(factor: 1.0)) }
        public static var loose: LineHeight { LineHeight(baselineInterval: .multiple(factor: 1.5)) }

        public static func multiple(factor: CGFloat) -> LineHeight { LineHeight(baselineInterval: .multiple(factor: factor)) }
        public static func leading(increase: CGFloat) -> LineHeight { LineHeight(baselineInterval: .leading(increase: increase)) }
        public static func exact(points: CGFloat) -> LineHeight { LineHeight(baselineInterval: .exact(points: points)) }

        public static func == (a: LineHeight, b: LineHeight) -> Bool { a.baselineInterval == b.baselineInterval }
        public func hash(into hasher: inout Hasher) { hasher.combine(baselineInterval) }
        public var hashValue: Int { var hasher = Hasher(); hash(into: &hasher); return hasher.finalize() }
        public func encode(to encoder: any Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(baselineInterval, forKey: .baselineInterval)
        }
        public init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            baselineInterval = try container.decode(BaselineIntervalStorage.self, forKey: .baselineInterval)
        }
        enum CodingKeys: CodingKey { case baselineInterval }
    }

    public enum TextAlignment: CaseIterable, Codable, Hashable, Sendable {
        case left
        case center
        case right

        public typealias AllCases = [TextAlignment]
        nonisolated public static var allCases: [TextAlignment] { [.left, .center, .right] }
        public static func == (a: TextAlignment, b: TextAlignment) -> Bool {
            switch (a, b) {
            case (.left, .left), (.center, .center), (.right, .right): return true
            default: return false
            }
        }
        public func hash(into hasher: inout Hasher) {
            switch self {
            case .left: hasher.combine(0)
            case .center: hasher.combine(1)
            case .right: hasher.combine(2)
            }
        }
        public var hashValue: Int { var hasher = Hasher(); hash(into: &hasher); return hasher.finalize() }
        public func encode(to encoder: any Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            switch self {
            case .left: _ = container.nestedContainer(keyedBy: LeftCodingKeys.self, forKey: .left)
            case .center: _ = container.nestedContainer(keyedBy: CenterCodingKeys.self, forKey: .center)
            case .right: _ = container.nestedContainer(keyedBy: RightCodingKeys.self, forKey: .right)
            }
        }
        public init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            if container.contains(.left) { self = .left }
            else if container.contains(.center) { self = .center }
            else if container.contains(.right) { self = .right }
            else { throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Unknown TextAlignment")) }
        }
        enum CodingKeys: CodingKey { case left, center, right }
        enum LeftCodingKeys: CodingKey {}
        enum CenterCodingKeys: CodingKey {}
        enum RightCodingKeys: CodingKey {}
    }
}

extension AttributeScopes {
    public struct CoreTextAttributes {
    }
}

extension AttributeScopes.CoreTextAttributes {
    @frozen public enum LineHeightAttribute: AttributedStringKey {
        public typealias Value = AttributedString.LineHeight
        public static let name: String = "CoreText.LineHeight"
        public static let runBoundaries: AttributedString.AttributeRunBoundaries? = nil
    }

    @frozen public enum TextAlignmentAttribute: CodableAttributedStringKey {
        public typealias Value = AttributedString.TextAlignment
        public static let name: String = "CoreText.TextAlignment"
        public static let runBoundaries: AttributedString.AttributeRunBoundaries? = nil
    }
}
