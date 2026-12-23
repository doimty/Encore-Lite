import Foundation

extension PKMerchantCapability {
    public static var capability3DS: PKMerchantCapability { PKMerchantCapability(rawValue: 1) }
}

extension PKIdentityNationalIDCardDescriptor {
    public var region: Locale.Region? {
        get { regionCode.map { Locale.Region($0) } }
        set { regionCode = newValue?.identifier }
    }
}
