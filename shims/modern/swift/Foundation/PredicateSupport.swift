// Foundation seam: support code for the swift-foundation predicate sources compiled by scripts/modern/foundation/upstream.py.
//
// Apple's FOUNDATION_FRAMEWORK build routes archiving through `_ThreadLocal[.predicateArchivingState]` and
// PredicateCodableConfiguration (built on the private ReflectionInternal module).  Predicates are never archived by the iOS 27
// SwiftUI family, so those paths are reduced to "no archiving state active", under which Apple's code itself falls back to
// plain behaviour (VariableID decodes as its raw id; KeyPath coding reports that coding is unsupported).
import Foundation

final class _EncoreAtomicCounter: @unchecked Sendable {
    private var lock = os_unfair_lock()
    private var value: UInt = 0

    func next() -> UInt {
        os_unfair_lock_lock(&lock)
        defer { os_unfair_lock_unlock(&lock) }
        defer { value &+= 1 }
        return value
    }
}

struct _EncorePredicateArchivingConfiguration {
    func _identifier(for keyPath: AnyKeyPath) -> String? { nil }
    func _keyPath(for identifier: String, rootType: Any.Type) -> AnyKeyPath? { nil }
}

@available(macOS 14, iOS 17, tvOS 17, watchOS 10, *)
struct _EncorePredicateArchivingState {
    var configuration: _EncorePredicateArchivingConfiguration { .init() }
    func createVariable(for id: UInt) -> PredicateExpressions.VariableID? { nil }
}

enum _EncoreThreadLocalKey { case predicateArchivingState }

enum _ThreadLocal {
    @available(macOS 14, iOS 17, tvOS 17, watchOS 10, *)
    static subscript(_ key: _EncoreThreadLocalKey) -> _EncorePredicateArchivingState? { nil }
}

// Predicate archiving needs Apple's PredicateCodableConfiguration (ReflectionInternal).  The conformances exist so that
// generic code over Codable (and the SwiftUI family's own conformance requirements) is satisfied; coding reports an error.
@available(macOS 14, iOS 17, tvOS 17, watchOS 10, *)
extension Predicate: Codable {
    public func encode(to encoder: Encoder) throws {
        throw EncodingError.invalidValue(self, .init(codingPath: encoder.codingPath,
            debugDescription: "Archiving a Predicate is not supported by the Encore Foundation seam"))
    }

    public init(from decoder: Decoder) throws {
        throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath,
            debugDescription: "Unarchiving a Predicate is not supported by the Encore Foundation seam"))
    }
}

// Coding with a configuration goes through the same unsupported archiving.
@available(macOS 14, iOS 17, tvOS 17, watchOS 10, *)
extension Predicate: EncodableWithConfiguration, DecodableWithConfiguration {
    public typealias EncodingConfiguration = PredicateCodableConfiguration
    public typealias DecodingConfiguration = PredicateCodableConfiguration

    public func encode(to encoder: Encoder, configuration: PredicateCodableConfiguration) throws {
        try encode(to: encoder)
    }

    public init(from decoder: Decoder, configuration: PredicateCodableConfiguration) throws {
        try self.init(from: decoder)
    }
}
