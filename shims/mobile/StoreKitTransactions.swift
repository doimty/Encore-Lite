// StoreKit 2 members added in iOS 17-26 that apps built for iOS 18 use
// unconditionally. iOS 16's StoreKit already has Transaction, RenewalInfo and
// Product; the new values are read from the App Store's signed JSON
// (jsonRepresentation), which carries them on iOS 16 too.
//
// Functions keep Apple's symbol names via @_silgen_name. New types are defined
// here and their type metadata, descriptors and conformances are exported
// under Apple's names through shims/mobile/aliases.txt.
import Foundation
import StoreKit

private func encoreJSONObject(_ data: Data) -> [String: Any] {
    (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
}

private func encoreMilliunits(_ value: Any?) -> Decimal? {
    guard let number = value as? NSNumber else { return nil }
    return number.decimalValue / 1000
}

private func encoreCurrency(_ value: Any?) -> Locale.Currency? {
    (value as? String).map { Locale.Currency($0) }
}

private func encoreDate(_ value: Any?) -> Date? {
    (value as? NSNumber).map { Date(timeIntervalSince1970: $0.doubleValue / 1000) }
}

// MARK: - New types

public struct EncoreTransactionReason: RawRepresentable, Hashable, Sendable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let purchase = EncoreTransactionReason(rawValue: "PURCHASE")
    public static let renewal = EncoreTransactionReason(rawValue: "RENEWAL")
}

public struct EncoreOfferPaymentMode: RawRepresentable, Hashable, Sendable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let freeTrial = EncoreOfferPaymentMode(rawValue: "FREE_TRIAL")
    public static let payAsYouGo = EncoreOfferPaymentMode(rawValue: "PAY_AS_YOU_GO")
    public static let payUpFront = EncoreOfferPaymentMode(rawValue: "PAY_UP_FRONT")
}

public struct EncoreTransactionOffer: Hashable, Sendable {
    public let id: String?
    public let type: Transaction.OfferType
    public let paymentMode: EncoreOfferPaymentMode?
}

public struct EncoreBillingPlanType: RawRepresentable, Hashable, Sendable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let monthly = EncoreBillingPlanType(rawValue: "MONTHLY")
    public static let upFront = EncoreBillingPlanType(rawValue: "UP_FRONT")
}

// Pricing terms (billing plans) do not exist on iOS 16; pricingTerms is empty.
public struct EncorePricingTerms: Sendable {
    public let billingPlanType: EncoreBillingPlanType
    public let billingPrice: Decimal
    public let billingDisplayPrice: String
    public let billingPeriod: Product.SubscriptionPeriod
    public let subscriptionOffers: [Product.SubscriptionOffer]
}

// MARK: - Transaction

extension Transaction {
    private var encoreJSON: [String: Any] { encoreJSONObject(jsonRepresentation) }

    @_silgen_name("$s8StoreKit11TransactionV6reasonAC6ReasonVvg")
    public func _encoreReason() -> EncoreTransactionReason {
        (encoreJSON["transactionReason"] as? String).map(EncoreTransactionReason.init(rawValue:)) ?? .purchase
    }

    @_silgen_name("$s8StoreKit11TransactionV5offerAC5OfferVSgvg")
    public func _encoreOffer() -> EncoreTransactionOffer? {
        guard let type = offerType else { return nil }
        let mode = (encoreJSON["offerDiscountType"] as? String).map(EncoreOfferPaymentMode.init(rawValue:))
        return EncoreTransactionOffer(id: offerID, type: type, paymentMode: mode)
    }

    @_silgen_name("$s8StoreKit11TransactionV5priceSo9NSDecimalaSgvg")
    public func _encorePrice() -> Decimal? { encoreMilliunits(encoreJSON["price"]) }

    @_silgen_name("$s8StoreKit11TransactionV8currency10Foundation6LocaleV8CurrencyVSgvg")
    public func _encoreCurrency() -> Locale.Currency? { encoreCurrency(encoreJSON["currency"]) }

    @_silgen_name("$s8StoreKit11TransactionV21storefrontCountryCodeSSvg")
    public func _encoreStorefrontCountryCode() -> String { encoreJSON["storefront"] as? String ?? "" }

    @_silgen_name("$s8StoreKit11TransactionV18subscriptionStatusAA7ProductV16SubscriptionInfoV0E0VSgvg")
    public func _encoreSubscriptionStatus() async -> Product.SubscriptionInfo.Status? {
        guard let group = subscriptionGroupID,
              let statuses = try? await Product.SubscriptionInfo.status(for: group) else { return nil }
        let original = originalID
        return statuses.first { status in
            if case .verified(let transaction) = status.transaction { return transaction.originalID == original }
            return false
        } ?? statuses.first
    }
}

// MARK: - New type accessors

extension EncoreTransactionOffer {
    @_silgen_name("$s8StoreKit11TransactionV5OfferV2idSSSgvg")
    public func _encoreID() -> String? { id }
    @_silgen_name("$s8StoreKit11TransactionV5OfferV4typeAC0D4TypeVvg")
    public func _encoreType() -> Transaction.OfferType { type }
    @_silgen_name("$s8StoreKit11TransactionV5OfferV11paymentModeAE07PaymentF0VSgvg")
    public func _encorePaymentMode() -> EncoreOfferPaymentMode? { paymentMode }
}

extension EncoreTransactionReason {
    @_silgen_name("$s8StoreKit11TransactionV6ReasonV7renewalAEvgZ")
    public static func _encoreRenewal() -> EncoreTransactionReason { .renewal }
    @_silgen_name("$s8StoreKit11TransactionV6ReasonV8purchaseAEvgZ")
    public static func _encorePurchase() -> EncoreTransactionReason { .purchase }
    @_silgen_name("$s8StoreKit11TransactionV6ReasonV8rawValueSSvg")
    public func _encoreRawValue() -> String { rawValue }
}

extension EncoreOfferPaymentMode {
    @_silgen_name("$s8StoreKit11TransactionV5OfferV11PaymentModeV9freeTrialAGvgZ")
    public static func _encoreFreeTrial() -> EncoreOfferPaymentMode { .freeTrial }
    @_silgen_name("$s8StoreKit11TransactionV5OfferV11PaymentModeV10payAsYouGoAGvgZ")
    public static func _encorePayAsYouGo() -> EncoreOfferPaymentMode { .payAsYouGo }
    @_silgen_name("$s8StoreKit11TransactionV5OfferV11PaymentModeV10payUpFrontAGvgZ")
    public static func _encorePayUpFront() -> EncoreOfferPaymentMode { .payUpFront }
}

extension EncoreBillingPlanType {
    @_silgen_name("$s8StoreKit7ProductV16SubscriptionInfoV15BillingPlanTypeV7monthlyAGvgZ")
    public static func _encoreMonthly() -> EncoreBillingPlanType { .monthly }
    @_silgen_name("$s8StoreKit7ProductV16SubscriptionInfoV15BillingPlanTypeV7upFrontAGvgZ")
    public static func _encoreUpFront() -> EncoreBillingPlanType { .upFront }
    @_silgen_name("$s8StoreKit7ProductV16SubscriptionInfoV15BillingPlanTypeV8rawValueSSvg")
    public func _encoreRawValue() -> String { rawValue }
}

extension EncorePricingTerms {
    @_silgen_name("$s8StoreKit7ProductV16SubscriptionInfoV12PricingTermsV15billingPlanTypeAE07BillingiJ0Vvg")
    public func _encoreBillingPlanType() -> EncoreBillingPlanType { billingPlanType }
    @_silgen_name("$s8StoreKit7ProductV16SubscriptionInfoV12PricingTermsV12billingPriceSo9NSDecimalavg")
    public func _encoreBillingPrice() -> Decimal { billingPrice }
    @_silgen_name("$s8StoreKit7ProductV16SubscriptionInfoV12PricingTermsV19billingDisplayPriceSSvg")
    public func _encoreBillingDisplayPrice() -> String { billingDisplayPrice }
    @_silgen_name("$s8StoreKit7ProductV16SubscriptionInfoV12PricingTermsV13billingPeriodAC0dI0Vvg")
    public func _encoreBillingPeriod() -> Product.SubscriptionPeriod { billingPeriod }
    @_silgen_name("$s8StoreKit7ProductV16SubscriptionInfoV12PricingTermsV18subscriptionOffersSayAC0D5OfferVGvg")
    public func _encoreSubscriptionOffers() -> [Product.SubscriptionOffer] { subscriptionOffers }
}

// MARK: - Product

extension Product.SubscriptionInfo {
    @_silgen_name("$s8StoreKit7ProductV16SubscriptionInfoV12pricingTermsSayAE07PricingG0VGvg")
    public func _encorePricingTerms() -> [EncorePricingTerms] { [] }
}

extension Product.SubscriptionInfo.RenewalInfo {
    private var encoreJSON: [String: Any] { encoreJSONObject(jsonRepresentation) }

    @_silgen_name("$s8StoreKit7ProductV16SubscriptionInfoV07RenewalE0V11renewalDate10Foundation0H0VSgvg")
    public func _encoreRenewalDate() -> Date? { encoreDate(encoreJSON["renewalDate"]) }
    @_silgen_name("$s8StoreKit7ProductV16SubscriptionInfoV07RenewalE0V12renewalPriceSo9NSDecimalaSgvg")
    public func _encoreRenewalPrice() -> Decimal? { encoreMilliunits(encoreJSON["renewalPrice"]) }
    @_silgen_name("$s8StoreKit7ProductV16SubscriptionInfoV07RenewalE0V8currency10Foundation6LocaleV8CurrencyVSgvg")
    public func _encoreCurrency() -> Locale.Currency? { encoreCurrency(encoreJSON["currency"]) }
}

extension Product.PurchaseOption {
    // iOS 16 has no billing plans; the App Store default plan applies.
    @_silgen_name("$s8StoreKit7ProductV14PurchaseOptionV15billingPlanTypeyAeC16SubscriptionInfoV07BillinggH0VFZ")
    public static func _encoreBillingPlanType(_ plan: EncoreBillingPlanType) -> Product.PurchaseOption {
        .custom(key: "billingPlanType", value: plan.rawValue)
    }
    // JWS-signed promotional offers need iOS 17.4+; without them the purchase
    // proceeds without the offer.
    @_silgen_name("$s8StoreKit7ProductV14PurchaseOptionV16promotionalOffer_10compactJWSSayAEGSS_SStFZ")
    public static func _encorePromotionalOffer(_ offerID: String, compactJWS: String) -> [Product.PurchaseOption] { [] }
}

// MARK: - Storefront

extension Storefront {
    // iOS 17 added the storefront's locale as a stored property; apps reach
    // `currency` and friends through its getter. iOS 16's Storefront has only the
    // country code and id, and the App Store storefront follows the device region.
    @_silgen_name("$s8StoreKit10StorefrontV13localeStorage10Foundation6LocaleVvg")
    public func _encoreLocaleStorage() -> Locale { Locale.autoupdatingCurrent }
}
