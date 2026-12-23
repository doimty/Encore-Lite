// MarketplaceKit does not exist on iOS 16. Apps that require iOS 17.4+
// ask AppDistributor.current unconditionally. A rewritten app on iOS 16 was
// installed from the App Store, or from TestFlight when it carries a sandbox
// receipt, so report that instead of crashing on a missing framework.
import Foundation

public enum AppDistributor: Sendable {
    case appStore
    case testFlight
    case marketplace(String)
    case web
    case other

    public static var current: AppDistributor {
        get async throws {
            Bundle.main.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt" ? .testFlight : .appStore
        }
    }
}

// Browsers compare URL.scheme before deciding how to handle navigation.
// Recognizing the scheme does not provide an installation service on iOS 16.
public var MarketplaceKitURIScheme: String { "marketplace-kit" }
