// Module DataDetection: the Swift DataDetector API of iOS 27 (DataDetector.Match & co) on iOS 16.
// SwiftUI scans Text content with String.dataDetectorMatches(_:options:). iOS 16 has NSDataDetector
// but not the DDScanner API the iOS 27 framework wraps, so matches come from NSDataDetector
// (links, e-mail addresses, phone numbers, postal addresses, calendar dates); the DDScannerResult of
// iOS 27 matches (originalResult) is nil. Layouts and case order as in the iOS 27 framework.
import Foundation

public enum DataDetector {
    public struct MatchType: OptionSet, Hashable, Sendable {
        public let rawValue: UInt64
        public init(rawValue: UInt64) { self.rawValue = rawValue }

        public static let link = MatchType(rawValue: 1 << 0)
        public static let emailAddress = MatchType(rawValue: 1 << 1)
        public static let phoneNumber = MatchType(rawValue: 1 << 2)
        public static let postalAddress = MatchType(rawValue: 1 << 3)
        public static let calendarEvent = MatchType(rawValue: 1 << 4)
        public static let moneyAmount = MatchType(rawValue: 1 << 5)
        public static let flightNumber = MatchType(rawValue: 1 << 6)
        public static let shipmentTrackingNumber = MatchType(rawValue: 1 << 7)
        public static let measurement = MatchType(rawValue: 1 << 8)
        public static let authorizationCode = MatchType(rawValue: 1 << 9)
        public static let invitation = MatchType(rawValue: 1 << 10)
        public static let legalPersonIdentifier = MatchType(rawValue: 1 << 11)
        public static let paymentIdentifier = MatchType(rawValue: 1 << 12)
    }

    public struct Options: Hashable, Codable {
        public var documentDate: Date?
        public var documentTimeZone: TimeZone?
        public var documentLanguageCode: Locale.LanguageCode?
        public var documentRegion: Locale.Region?

        public init(documentDate: Date? = nil, documentTimeZone: TimeZone? = nil, documentLanguageCode: Locale.LanguageCode? = nil,
                    documentRegion: Locale.Region? = nil) {
            self.documentDate = documentDate
            self.documentTimeZone = documentTimeZone
            self.documentLanguageCode = documentLanguageCode
            self.documentRegion = documentRegion
        }
    }

    public struct Match {
        public let originalRange: NSRange
        public let range: Range<String.Index>?
        public let preferredHighlightStyle: HighlightStyle
        public let details: SemanticDetails
        /// Backing store of the iOS 27 `originalResult: DDScannerResult?` (see graphics/DataDetectionModern.m).
        internal let _originalResult: AnyObject?

        internal init(originalRange: NSRange, range: Range<String.Index>?, preferredHighlightStyle: HighlightStyle, details: SemanticDetails) {
            self.originalRange = originalRange
            self.range = range
            self.preferredHighlightStyle = preferredHighlightStyle
            self.details = details
            self._originalResult = nil
        }

        public enum HighlightStyle: Hashable {
            case hidden
            case url
            case regular

            /// The highlight color for the `regular` style from a base color; light colors get a more
            /// opaque highlight (brightness above 0.98 and saturation below 0.02: 0.46, else 0.26).
            public func regularHighlightColorFromColor(hue: Float, saturation: Float, brightness: Float, opacity: Float)
                -> (hue: Float, saturation: Float, brightness: Float, opacity: Float) {
                let factor: Float = (brightness > 0.98 && saturation < 0.02) ? 0.46 : 0.26
                return (hue, saturation, brightness, opacity * factor)
            }
        }

        public enum SemanticDetails {
            case link(Link)
            case emailAddress(EmailAddress)
            case phoneNumber(PhoneNumber)
            case postalAddress(PostalAddress)
            case calendarEvent(CalendarEvent)
            case moneyAmount(MoneyAmount)
            case flightNumber(FlightNumber)
            case shipmentTrackingNumber(ShipmentTrackingNumber)
            case measurement(Measurement)
            case authorizationCode(AuthorizationCode)
            case invitation(Invitation)
            case legalPersonIdentifier(LegalPersonIdentifier)
            case paymentIdentifier(PaymentIdentifier)

            public struct Link { public let url: URL }
            public struct EmailAddress { public let emailAddress: String; public let label: String? }
            public struct PhoneNumber { public let phoneNumber: String; public let label: String? }
            public struct PostalAddress {
                public let fullAddress: String
                public let street: String?
                public let city: String?
                public let state: String?
                public let postalCode: String?
                public let region: String?
                public let regionCode: Locale.Region?
                public let label: String?
            }
            public struct CalendarEvent {
                public let allDay: Bool
                public let startDate: Date?
                public let startTimeZone: TimeZone?
                public let endDate: Date?
                public let endTimeZone: TimeZone?
            }
            public struct MoneyAmount { public let currency: Locale.Currency; public let amount: Decimal }
            public struct FlightNumber { public let airlineCode: String; public let flightNumber: Int }
            public struct ShipmentTrackingNumber { public let carrier: String; public let trackingNumber: String; public let trackingURL: URL? }
            public struct Measurement { public let value: Double; public let possibleDimensions: [Dimension] }
            public struct AuthorizationCode { public let code: String }
            public struct Invitation {}
            public struct LegalPersonIdentifier {
                public enum IdentifierType { case driverLicense, taxIdentifier, nationalID }
                public let identifier: String
                public let type: IdentifierType
                public let regionCode: Locale.Region
            }
            public struct PaymentIdentifier {
                public enum PaymentSystem { case unifiedPaymentsInterface }
                public let identifier: String
                public let type: PaymentSystem
            }
        }
    }
}

extension StringProtocol {
    /// Matches of the requested kinds in the string, in order of appearance.
    public func dataDetectorMatches(_ types: DataDetector.MatchType, options: DataDetector.Options) -> some Sequence<DataDetector.Match> {
        encoreDataDetectorMatches(String(self), types: types, options: options)
    }
}

private func encoreDataDetectorMatches(_ string: String, types: DataDetector.MatchType, options: DataDetector.Options) -> [DataDetector.Match] {
    var checking: NSTextCheckingResult.CheckingType = []
    if !types.isDisjoint(with: [.link, .emailAddress]) { checking.insert(.link) }
    if types.contains(.phoneNumber) { checking.insert(.phoneNumber) }
    if types.contains(.postalAddress) { checking.insert(.address) }
    if types.contains(.calendarEvent) { checking.insert(.date) }
    guard !string.isEmpty, !checking.isEmpty, let detector = try? NSDataDetector(types: checking.rawValue) else { return [] }

    var matches: [DataDetector.Match] = []
    let whole = NSRange(string.startIndex..<string.endIndex, in: string)
    detector.enumerateMatches(in: string, options: [], range: whole) { result, _, _ in
        guard let result else { return }
        let range = Range(result.range, in: string)
        var details: DataDetector.Match.SemanticDetails?
        var style = DataDetector.Match.HighlightStyle.regular
        switch result.resultType {
        case .link:
            guard let url = result.url else { return }
            if url.scheme == "mailto" {
                guard types.contains(.emailAddress) else { return }
                details = .emailAddress(.init(emailAddress: url.absoluteString.replacingOccurrences(of: "mailto:", with: ""), label: nil))
            } else {
                guard types.contains(.link) else { return }
                details = .link(.init(url: url))
            }
            style = .url
        case .phoneNumber:
            details = .phoneNumber(.init(phoneNumber: result.phoneNumber ?? "", label: nil))
        case .address:
            let parts = result.addressComponents ?? [:]
            details = .postalAddress(.init(fullAddress: range.map { String(string[$0]) } ?? "", street: parts[.street], city: parts[.city],
                                           state: parts[.state], postalCode: parts[.zip], region: parts[.country], regionCode: nil, label: nil))
        case .date:
            let start = result.date
            details = .calendarEvent(.init(allDay: false, startDate: start, startTimeZone: result.timeZone,
                                           endDate: start.map { $0.addingTimeInterval(result.duration) }, endTimeZone: result.timeZone))
        default:
            return
        }
        if let details {
            matches.append(.init(originalRange: result.range, range: range, preferredHighlightStyle: style, details: details))
        }
    }
    return matches
}

/// Target of the DataDetector.Match.originalResult thunk in graphics/DataDetectionModern.m: takes the
/// address of a Match, returns its DDScannerResult (+1, nil here).
@_cdecl("encore_dd_match_original_result")
public func _encoreMatchOriginalResult(_ match: UnsafeRawPointer) -> UnsafeMutableRawPointer? {
    let value = match.assumingMemoryBound(to: DataDetector.Match.self).pointee
    guard let object = value._originalResult else { return nil }
    return Unmanaged.passRetained(object).toOpaque()
}
