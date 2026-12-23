import ContactProvider
import Foundation

@main struct ContactAvailabilityTest {
    static func main() throws {
        let domain: any ContactProviderDomain = DefaultContactProviderDomain()
        precondition(!domain.identifier.isEmpty && domain.identifier == DefaultContactProviderDomain.identifier)
        precondition(domain.userInfo.isEmpty)
        let root = ContactItem.Identifier.rootContainer
        precondition(root == ContactItem.Identifier(root.value))
        for i in 0..<128 {
            do {
                let manager = try i.isMultiple(of: 2) ? ContactProviderManager()
                    : ContactProviderManager(domainIdentifier: "org.encorelite.test")
                preconditionFailure("Created a contact provider manager on iOS 16: \(manager.isEnabled)")
            } catch ContactProviderError.featureNotAvailable {
                let error = ContactProviderError.featureNotAvailable as NSError
                precondition(!error.localizedDescription.isEmpty)
            }
        }
        print("ContactProvider reported featureNotAvailable for 128 default and explicit domains")
    }
}
