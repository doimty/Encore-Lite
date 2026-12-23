// Foundation seam: PredicateCodableConfiguration (iOS 17).
//
// Apple's type lists the types and key paths a predicate archive may mention (built on the private ReflectionInternal
// module). Archiving itself is not supported by this seam (PredicateSupport.swift: Predicate coding reports an error),
// so the configuration only has to accept what callers register: the allowed types and key paths are remembered with their
// identifiers, which keeps `allowType`/`allowKeyPath` sequences, copies and `debugDescription` well defined.
import Foundation

public struct PredicateCodableConfiguration: @unchecked Sendable, CustomDebugStringConvertible {
    var typeIdentifiers: [ObjectIdentifier: String] = [:]
    var keyPathIdentifiers: [AnyKeyPath: String] = [:]

    public static var standardConfiguration: PredicateCodableConfiguration { PredicateCodableConfiguration() }

    public init() {}

    public mutating func allowType(_ type: Any.Type, identifier: String? = nil) {
        typeIdentifiers[ObjectIdentifier(type)] = identifier ?? _typeName(type, qualified: true)
    }

    public mutating func allowKeyPath(_ keyPath: AnyKeyPath, identifier: String) {
        keyPathIdentifiers[keyPath] = identifier
    }

    public var debugDescription: String {
        "PredicateCodableConfiguration(types: \(typeIdentifiers.count), keyPaths: \(keyPathIdentifiers.count))"
    }
}
