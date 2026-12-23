// StoreKit 2 members of iOS 17 on iOS 16's StoreKit, under Apple's names.
import StoreKit
import UIKit

extension Product.SubscriptionInfo {
    // iOS 16 keeps the product's JSON in the private `backing` value; the level is its "subscriptionFamilyRank"
    // (what StoreKit's own back-deployed code reads). Level 1, the highest, if it cannot be read.
    public var encoreGroupLevel: Int {
        @_silgen_name("$s8StoreKit7ProductV16SubscriptionInfoV10groupLevelSivg")
        get {
            func child(_ value: Any, _ label: String) -> Any? {
                for (name, element) in Mirror(reflecting: value).children {
                    if name == label { return element }
                    // A BackingValue case wrapping a dictionary.
                    if name == "dictionary", let dictionary = element as? [String: Any] { return dictionary[label] }
                }
                return (value as? [String: Any])?[label]
            }
            guard let backing = child(self, "backing"),
                  let attributes = child(backing, "attributes"),
                  let rank = child(attributes, "subscriptionFamilyRank") else { return 1 }
            guard let (_, number) = Mirror(reflecting: rank).children.first else { return 1 }
            if let number = number as? Double { return Int(exactly: number.rounded()) ?? 1 }
            if let number = number as? Int64 { return Int(clamping: number) }
            return (number as? String).flatMap(Int.init) ?? 1
        }
    }
}

extension AppStore {
    // iOS 16's sheet cannot be limited to one group; it shows the app's subscriptions.
    @MainActor
    @_silgen_name("$s8StoreKit03AppA0O23showManageSubscriptions2in19subscriptionGroupIDySo13UIWindowSceneC_SStYaKFZ")
    public static func encoreShowManageSubscriptions(in scene: UIWindowScene, subscriptionGroupID: String) async throws {
        try await AppStore.showManageSubscriptions(in: scene)
    }
}
