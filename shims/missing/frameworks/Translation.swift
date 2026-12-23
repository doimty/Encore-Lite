// iOS 16 has no on-device translation service for apps: every language pair is
// reported as unsupported and a session refuses to translate.
// Built with -module-abi-name Translation; do not `import Translation` here.
import Foundation

public struct TranslationError: LocalizedError {
    private let reason: String
    public static let unsupportedLanguagePairing = TranslationError(reason: "Translation is not available on this system.")
    public var errorDescription: String? { reason }
}

public class LanguageAvailability {
    public enum Status: Equatable, Hashable, Sendable {
        case installed
        case supported
        case unsupported
    }

    public init() {}
    public var supportedLanguages: [Locale.Language] { get async { [] } }
    public func status(from source: Locale.Language, to target: Locale.Language?) async -> Status { .unsupported }
}

public class TranslationSession {
    public struct Configuration: Equatable {
        public var source: Locale.Language?
        public var target: Locale.Language?
        public private(set) var version: Int = 0
        public init(source: Locale.Language? = nil, target: Locale.Language? = nil) {
            self.source = source
            self.target = target
        }
        public mutating func invalidate() { version += 1 }
    }

    public struct Request {
        public var sourceText: String
        public var clientIdentifier: String?
        public init(sourceText: String, clientIdentifier: String? = nil) {
            self.sourceText = sourceText
            self.clientIdentifier = clientIdentifier
        }
    }

    public struct Response: Sendable {
        public let sourceLanguage: Locale.Language
        public let targetLanguage: Locale.Language
        public let sourceText: String
        public let targetText: String
        public let clientIdentifier: String?
        public init(sourceLanguage: Locale.Language, targetLanguage: Locale.Language, sourceText: String,
                    targetText: String, clientIdentifier: String? = nil) {
            self.sourceLanguage = sourceLanguage
            self.targetLanguage = targetLanguage
            self.sourceText = sourceText
            self.targetText = targetText
            self.clientIdentifier = clientIdentifier
        }
    }

    // Apps receive sessions from SwiftUI; none is created on iOS 16.
    init() {}

    public func translations(from batch: [Request]) async throws -> [Response] {
        throw TranslationError.unsupportedLanguagePairing
    }
    public func translate(_ string: String) async throws -> Response {
        throw TranslationError.unsupportedLanguagePairing
    }
    public func prepareTranslation() async throws {
        throw TranslationError.unsupportedLanguagePairing
    }
}
