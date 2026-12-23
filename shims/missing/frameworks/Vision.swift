// The iOS 18 Swift text-recognition API on top of iOS 16's VNRecognizeTextRequest.
// Built with -module-abi-name Vision; do not `import Vision` here.
import CoreGraphics
import CoreMedia
import CoreVideo
import Foundation
import ImageIO

public struct NormalizedPoint: Equatable, Hashable, Codable, Sendable {
    public let x: CGFloat
    public let y: CGFloat
    public init(x: CGFloat, y: CGFloat) { self.x = x; self.y = y }
    public var cgPoint: CGPoint { CGPoint(x: x, y: y) }
}

public struct NormalizedRect: Equatable, Hashable, Codable, Sendable, CustomStringConvertible {
    public let cgRect: CGRect
    public init(x: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat) {
        cgRect = CGRect(x: x, y: y, width: width, height: height)
    }
    public init(normalizedRect: CGRect) { cgRect = normalizedRect }
    public static var fullImage: NormalizedRect { NormalizedRect(x: 0, y: 0, width: 1, height: 1) }
    public var origin: CGPoint { cgRect.origin }
    public var width: CGFloat { cgRect.width }
    public var height: CGFloat { cgRect.height }
    public var description: String { "\(cgRect)" }
    public static func == (a: NormalizedRect, b: NormalizedRect) -> Bool { a.cgRect == b.cgRect }
    public func hash(into hasher: inout Hasher) {
        for value in [cgRect.origin.x, cgRect.origin.y, cgRect.width, cgRect.height] { hasher.combine(value) }
    }
}

public protocol BoundingBoxProviding {
    var boundingBox: NormalizedRect { get }
}

public protocol QuadrilateralProviding: BoundingBoxProviding {
    var topLeft: NormalizedPoint { get }
    var topRight: NormalizedPoint { get }
    var bottomRight: NormalizedPoint { get }
    var bottomLeft: NormalizedPoint { get }
}

extension QuadrilateralProviding {
    public var boundingBox: NormalizedRect {
        let xs = [topLeft.x, topRight.x, bottomRight.x, bottomLeft.x]
        let ys = [topLeft.y, topRight.y, bottomRight.y, bottomLeft.y]
        let x = xs.min()!, y = ys.min()!
        return NormalizedRect(x: x, y: y, width: xs.max()! - x, height: ys.max()! - y)
    }
}

public protocol VisionObservation: CustomStringConvertible, Codable, Hashable, Sendable {
    var uuid: UUID { get }
    var confidence: Float { get }
    var timeRange: CMTimeRange? { get }
}

public struct RecognizedText: Equatable, Hashable, Codable, @unchecked Sendable, CustomStringConvertible {
    private let text: String
    private let score: Float
    fileprivate init(text: String, score: Float) { self.text = text; self.score = score }
    public var string: String { text }
    public var confidence: Float { score }
    public var description: String { text }
}

public struct RecognizedTextObservation: VisionObservation, QuadrilateralProviding {
    public let topLeft: NormalizedPoint
    public let topRight: NormalizedPoint
    public let bottomRight: NormalizedPoint
    public let bottomLeft: NormalizedPoint
    public let uuid: UUID
    public let confidence: Float
    private let candidates: [RecognizedText]
    public var timeRange: CMTimeRange? { nil }

    fileprivate init(_ line: EncoreTextLine) {
        func point(_ p: CGPoint) -> NormalizedPoint { NormalizedPoint(x: p.x, y: p.y) }
        topLeft = point(line.topLeft)
        topRight = point(line.topRight)
        bottomRight = point(line.bottomRight)
        bottomLeft = point(line.bottomLeft)
        uuid = line.uuid
        confidence = line.confidence
        candidates = line.candidates.map { RecognizedText(text: $0.string, score: $0.confidence) }
    }

    public func topCandidates(_ maxCandidateCount: Int) -> [RecognizedText] {
        Array(candidates.prefix(max(0, maxCandidateCount)))
    }
    public var description: String { "RecognizedTextObservation \(candidates.first?.string ?? "")" }
}

public struct EncoreImageSource: @unchecked Sendable {
    let image: CGImage?
    let pixelBuffer: CVPixelBuffer?
}

public protocol VisionRequest: CustomStringConvertible, Hashable, Sendable {
    associatedtype Result
}

extension VisionRequest {
    public var description: String { String(describing: Self.self) }
}

public protocol ImageProcessingRequest: VisionRequest {
    var regionOfInterest: NormalizedRect { get set }
    func _encorePerform(on source: EncoreImageSource, orientation: CGImagePropertyOrientation?) async throws -> Result
}

extension ImageProcessingRequest {
    public func perform(on pixelBuffer: CVPixelBuffer,
                        orientation: CGImagePropertyOrientation? = nil) async throws -> Result {
        try await _encorePerform(on: EncoreImageSource(image: nil, pixelBuffer: pixelBuffer), orientation: orientation)
    }
    public func perform(on image: CGImage,
                        orientation: CGImagePropertyOrientation? = nil) async throws -> Result {
        try await _encorePerform(on: EncoreImageSource(image: image, pixelBuffer: nil), orientation: orientation)
    }
}

public struct RecognizeTextRequest: ImageProcessingRequest {
    public typealias Result = [RecognizedTextObservation]

    public enum Revision: Comparable, Sendable, Equatable, Codable, Hashable {
        case revision3
        public static func < (a: Revision, b: Revision) -> Bool { false }
        public static func == (a: Revision, b: Revision) -> Bool { true }
    }

    public enum RecognitionLevel: CaseIterable, Sendable, Equatable, Codable, Hashable {
        case accurate
        case fast
        public static func == (a: RecognitionLevel, b: RecognitionLevel) -> Bool {
            switch (a, b) {
            case (.accurate, .accurate), (.fast, .fast): return true
            default: return false
            }
        }
    }

    public let revision: Revision
    public static let supportedRevisions: [Revision] = [.revision3]
    public var minimumTextHeightFraction: Float = 0.03125
    public var recognitionLevel: RecognitionLevel = .accurate
    public var automaticallyDetectsLanguage = false
    public var recognitionLanguages: [Locale.Language] = [Locale.Language(identifier: "en-US")]
    public var usesLanguageCorrection = true
    public var customWords: [String] = []
    public var regionOfInterest: NormalizedRect = .fullImage

    public init(_ revision: Revision? = nil) { self.revision = revision ?? .revision3 }

    public var supportedRecognitionLanguages: [Locale.Language] {
        EncoreTextRecognizer.supportedLanguagesFast(recognitionLevel == .fast).map { Locale.Language(identifier: $0) }
    }

    // iOS 16 knows fewer languages, and one unknown entry fails the request.
    private func visionLanguages() -> [String] {
        let supported = EncoreTextRecognizer.supportedLanguagesFast(recognitionLevel == .fast)
        var chosen: [String] = []
        for language in recognitionLanguages {
            let wanted = Locale.Language(identifier: language.maximalIdentifier)
            let sameLanguage = supported.filter {
                Locale.Language(identifier: $0).languageCode == wanted.languageCode
            }
            let sameScript = sameLanguage.filter {
                Locale.Language(identifier: Locale.Language(identifier: $0).maximalIdentifier).script == wanted.script
            }
            let exact = sameScript.first {
                Locale.Language(identifier: $0).maximalIdentifier == wanted.maximalIdentifier
            }
            if let match = exact ?? sameScript.first ?? sameLanguage.first, !chosen.contains(match) {
                chosen.append(match)
            }
        }
        return chosen
    }

    public func _encorePerform(on source: EncoreImageSource,
                               orientation: CGImagePropertyOrientation?) async throws -> Result {
        try Task.checkCancellation()
        let settings = EncoreTextSettings()
        settings.fast = recognitionLevel == .fast
        settings.usesLanguageCorrection = usesLanguageCorrection
        settings.automaticallyDetectsLanguage = automaticallyDetectsLanguage
        settings.minimumTextHeight = minimumTextHeightFraction
        settings.languages = visionLanguages()
        settings.customWords = customWords
        settings.regionOfInterest = regionOfInterest.cgRect
        let raw = orientation?.rawValue ?? CGImagePropertyOrientation.up.rawValue
        return try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                continuation.resume(with: Swift.Result {
                    try EncoreTextRecognizer.lines(in: source.image, pixelBuffer: source.pixelBuffer,
                                                   orientation: raw, settings: settings)
                        .map { RecognizedTextObservation($0) }
                })
            }
        }
    }

    public static func == (a: RecognizeTextRequest, b: RecognizeTextRequest) -> Bool {
        a.revision == b.revision && a.recognitionLevel == b.recognitionLevel
            && a.minimumTextHeightFraction == b.minimumTextHeightFraction
            && a.automaticallyDetectsLanguage == b.automaticallyDetectsLanguage
            && a.recognitionLanguages == b.recognitionLanguages
            && a.usesLanguageCorrection == b.usesLanguageCorrection
            && a.customWords == b.customWords && a.regionOfInterest == b.regionOfInterest
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(recognitionLevel)
        hasher.combine(minimumTextHeightFraction)
        hasher.combine(recognitionLanguages)
        hasher.combine(regionOfInterest)
    }
}
