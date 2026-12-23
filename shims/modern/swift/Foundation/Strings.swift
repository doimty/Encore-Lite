// Foundation seam: String / Date additions that iOS 16's Foundation does not export under the iOS 27 names.
import Foundation

extension String {
    /// Exported under Apple's name by a weak alias (build_foundation_seam.py WEAK_ALIASES).
    /// iOS 18 moved `data(using:allowLossyConversion:)` onto String itself (swift-foundation); iOS 16 only has the
    /// StringProtocol generic.  Same result as NSString's conversion, which is what the generic one calls.
    @_silgen_name("encore_foundation_string_data_using")
    public func _encore_data(using encoding: String.Encoding, allowLossyConversion: Bool = false) -> Data? {
        (self as NSString).data(using: encoding.rawValue, allowLossyConversion: allowLossyConversion)
    }

    /// `String(_ characters: AttributedString.CharacterView)` is @_alwaysEmitIntoClient on iOS 17+ and calls this
    /// @usableFromInline initializer.
    public init(_characters characters: AttributedString.CharacterView) {
        self = String(characters[...])
    }
}

extension Date {
    // Comparable's operators are also specialised entry points on iOS 27 (concrete `Date` overloads).
    @_silgen_name("$s10Foundation4DateV2geoiySbAC_ACtFZ")
    public static func _encore_ge(_ lhs: Date, _ rhs: Date) -> Bool {
        lhs.timeIntervalSinceReferenceDate >= rhs.timeIntervalSinceReferenceDate
    }

    @_silgen_name("$s10Foundation4DateV2leoiySbAC_ACtFZ")
    public static func _encore_le(_ lhs: Date, _ rhs: Date) -> Bool {
        lhs.timeIntervalSinceReferenceDate <= rhs.timeIntervalSinceReferenceDate
    }
}
