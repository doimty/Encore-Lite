// Swift half of the iOS 17 passkey types; the classes are in
// AuthenticationServicesCompat.m. Built with -module-abi-name
// AuthenticationServices.
import Foundation

extension ASPasskeyCredentialIdentity {
    public convenience init(relyingPartyIdentifier: String, userName: String, credentialID: Data,
                            userHandle: Data, recordIdentifier: String? = nil) {
        self.init(__relyingPartyIdentifier: relyingPartyIdentifier, userName: userName,
                  credentialID: credentialID, userHandle: userHandle, recordIdentifier: recordIdentifier)
    }
}

extension ASPasskeyCredentialRequest {
    public var supportedAlgorithms: [ASCOSEAlgorithmIdentifier] {
        __supportedAlgorithms.map { ASCOSEAlgorithmIdentifier(rawValue: $0.intValue) }
    }
}

public struct ASAuthorizationPublicKeyCredentialLargeBlobAssertionOutput {
    public enum OperationResult {
        case read(data: Data?)
        case write(success: Bool)
    }
    public var result: OperationResult
}

public struct ASAuthorizationPublicKeyCredentialLargeBlobRegistrationOutput {
    public var isSupported: Bool
}
