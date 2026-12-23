// iOS 16 has no contact provider extension host. Apple's initializer
// documents featureNotAvailable on unsupported platforms. Never attempt
// registration, authorization, enumeration or access to a contact store.
import Contacts
import Foundation

public enum ContactProviderError: Error, Hashable {
    case extensionNotFound, itemsLimitReached, cannotEnumerate
    case pageExpired, changeAnchorExpired, featureNotAvailable, deniedByUser
    case enumerationTimeout, extensionInvalidated, extensionInvalidateTimeout
    case domainNotRegistered
}

extension ContactProviderError: LocalizedError, CustomNSError {
    public var errorDescription: String? {
        self == .featureNotAvailable ? "Contact provider extensions require iOS 18 or later." : nil
    }
    public var failureReason: String? {
        self == .featureNotAvailable ? "This system cannot host a contact provider extension." : nil
    }
    public var errorUserInfo: [String: Any] {
        var result: [String: Any] = [:]
        result[NSLocalizedDescriptionKey] = errorDescription
        result[NSLocalizedFailureReasonErrorKey] = failureReason
        return result
    }
}

public protocol ContactProviderDomain {
    var identifier: String { get }
    var displayName: String { get }
    var userInfo: [String: Any] { get }
}

// The default domain and root are local identifiers. No value is passed
// to Contacts or used to select a real domain.
public struct DefaultContactProviderDomain: ContactProviderDomain {
    public static let identifier = "org.encorelite.contacts.default"
    public var identifier: String { Self.identifier }
    public let displayName = "Contacts"
    public let userInfo: [String: Any] = [:]
    public init() {}
}

public enum ContactItem: Hashable {
    case contact(CNMutableContact, Identifier)

    public struct Identifier: Hashable {
        public let value: String
        public init(_ value: String) { self.value = value }
        public static let rootContainer = Identifier("org.encorelite.contacts.root")
    }
}

public class ContactProviderManager {
    public init(domainIdentifier: String = DefaultContactProviderDomain.identifier) throws {
        throw ContactProviderError.featureNotAvailable
    }

    public var domain: any ContactProviderDomain { DefaultContactProviderDomain() }
    public var isEnabled: Bool { false }
    public func enable() async throws { throw ContactProviderError.featureNotAvailable }
    public func disable() async throws { throw ContactProviderError.featureNotAvailable }
    public func signalEnumerator(for collection: ContactItem.Identifier = .rootContainer) async throws {
        throw ContactProviderError.featureNotAvailable
    }
    public func invalidate() async throws { throw ContactProviderError.featureNotAvailable }
    public func reset() async throws { throw ContactProviderError.featureNotAvailable }
}
