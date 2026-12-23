// RFC 9180 (HPKE) receiving side on iOS 16's HKDF, ECDH and AEAD, under the
// iOS 17 CryptoKit names. Built with -module-abi-name CryptoKit.
import CryptoKit
import Foundation

public protocol DiffieHellmanKeyAgreement: Sendable {
    associatedtype PublicKey: Sendable
    var publicKey: PublicKey { get }
    func sharedSecretFromKeyAgreement(with publicKeyShare: PublicKey) throws -> SharedSecret
}

public enum HPKE: Sendable {}

extension HPKE {
    public enum KEM: CaseIterable, Hashable, Sendable {
        case P256_HKDF_SHA256
        case P384_HKDF_SHA384
        case P521_HKDF_SHA512
        case Curve25519_HKDF_SHA256
    }

    public enum KDF: CaseIterable, Hashable, Sendable {
        case HKDF_SHA256
        case HKDF_SHA384
        case HKDF_SHA512
    }

    public enum AEAD: CaseIterable, Hashable, Sendable {
        case AES_GCM_128
        case AES_GCM_256
        case chaChaPoly
        case exportOnly
    }

    public struct Ciphersuite: Sendable {
        public let kem: KEM
        public let kdf: KDF
        public let aead: AEAD
        public init(kem: KEM, kdf: KDF, aead: AEAD) {
            self.kem = kem
            self.kdf = kdf
            self.aead = aead
        }
        public static let P256_SHA256_AES_GCM_256 =
            Ciphersuite(kem: .P256_HKDF_SHA256, kdf: .HKDF_SHA256, aead: .AES_GCM_256)
        public static let P384_SHA384_AES_GCM_256 =
            Ciphersuite(kem: .P384_HKDF_SHA384, kdf: .HKDF_SHA384, aead: .AES_GCM_256)
        public static let P521_SHA512_AES_GCM_256 =
            Ciphersuite(kem: .P521_HKDF_SHA512, kdf: .HKDF_SHA512, aead: .AES_GCM_256)
        public static let Curve25519_SHA256_ChachaPoly =
            Ciphersuite(kem: .Curve25519_HKDF_SHA256, kdf: .HKDF_SHA256, aead: .chaChaPoly)
    }

    public enum Errors: Error {
        case inconsistentParameters
        case inconsistentCiphersuiteAndKey
        case exportOnlyMode
        case inconsistentPSKInputs
        case expectedPSK
        case unexpectedPSK
        case outOfRangeSequenceNumber
        case ciphertextTooShort
    }
}

public protocol HPKEPublicKeySerialization: Sendable {
    init<D: ContiguousBytes>(_ serialization: D, kem: HPKE.KEM) throws
    func hpkeRepresentation(kem: HPKE.KEM) throws -> Data
}

public protocol HPKEDiffieHellmanPublicKey: HPKEPublicKeySerialization {
    associatedtype EphemeralPrivateKey: HPKEDiffieHellmanPrivateKeyGeneration
        where Self == EphemeralPrivateKey.PublicKey
}

public protocol HPKEDiffieHellmanPrivateKey: DiffieHellmanKeyAgreement
    where PublicKey: HPKEDiffieHellmanPublicKey {}

public protocol HPKEDiffieHellmanPrivateKeyGeneration: HPKEDiffieHellmanPrivateKey {
    init()
}

extension P256.KeyAgreement.PrivateKey: HPKEDiffieHellmanPrivateKeyGeneration {
    // iOS 16 only has init(compactRepresentable:). The name is Apple's: an
    // extension of another module's type would otherwise mangle differently.
    @_silgen_name("$s9CryptoKit4P256O12KeyAgreementO07PrivateD0VAGycfC")
    public init() { self.init(compactRepresentable: false) }
}

extension P256.KeyAgreement.PublicKey: HPKEDiffieHellmanPublicKey {
    public typealias EphemeralPrivateKey = P256.KeyAgreement.PrivateKey
    public init<D: ContiguousBytes>(_ serialization: D, kem: HPKE.KEM) throws {
        guard kem == .P256_HKDF_SHA256 else { throw HPKE.Errors.inconsistentCiphersuiteAndKey }
        try self.init(x963Representation: serialization.withUnsafeBytes { Data($0) })
    }
    public func hpkeRepresentation(kem: HPKE.KEM) throws -> Data {
        guard kem == .P256_HKDF_SHA256 else { throw HPKE.Errors.inconsistentCiphersuiteAndKey }
        return x963Representation
    }
}

private func bigEndian(_ value: Int, _ count: Int) -> Data {
    Data((0..<count).reversed().map { UInt8(truncatingIfNeeded: value >> ($0 * 8)) })
}

// The "labeled" HKDF of RFC 9180 section 4, for one hash and suite identifier.
private struct LabeledKDF: Sendable {
    let hash: HPKE.KDF
    let suite: Data

    var outputSize: Int {
        switch hash {
        case .HKDF_SHA256: return 32
        case .HKDF_SHA384: return 48
        case .HKDF_SHA512: return 64
        }
    }

    private func labelled(_ label: String) -> Data { Data("HPKE-v1".utf8) + suite + Data(label.utf8) }

    func extract(salt: Data, _ label: String, _ input: Data) -> Data {
        let key = SymmetricKey(data: labelled(label) + input)
        switch hash {
        case .HKDF_SHA256: return Data(HKDF<SHA256>.extract(inputKeyMaterial: key, salt: salt))
        case .HKDF_SHA384: return Data(HKDF<SHA384>.extract(inputKeyMaterial: key, salt: salt))
        case .HKDF_SHA512: return Data(HKDF<SHA512>.extract(inputKeyMaterial: key, salt: salt))
        }
    }

    func expand(_ key: Data, _ label: String, _ info: Data, _ count: Int) -> SymmetricKey {
        let context = bigEndian(count, 2) + labelled(label) + info
        switch hash {
        case .HKDF_SHA256: return HKDF<SHA256>.expand(pseudoRandomKey: key, info: context, outputByteCount: count)
        case .HKDF_SHA384: return HKDF<SHA384>.expand(pseudoRandomKey: key, info: context, outputByteCount: count)
        case .HKDF_SHA512: return HKDF<SHA512>.expand(pseudoRandomKey: key, info: context, outputByteCount: count)
        }
    }
}

private extension HPKE.KEM {
    var identifier: Int {
        switch self {
        case .P256_HKDF_SHA256: return 0x10
        case .P384_HKDF_SHA384: return 0x11
        case .P521_HKDF_SHA512: return 0x12
        case .Curve25519_HKDF_SHA256: return 0x20
        }
    }
    var hash: HPKE.KDF {
        switch self {
        case .P256_HKDF_SHA256, .Curve25519_HKDF_SHA256: return .HKDF_SHA256
        case .P384_HKDF_SHA384: return .HKDF_SHA384
        case .P521_HKDF_SHA512: return .HKDF_SHA512
        }
    }
}

private extension HPKE.Ciphersuite {
    var identifier: Data {
        let kdfID: Int
        switch kdf {
        case .HKDF_SHA256: kdfID = 1
        case .HKDF_SHA384: kdfID = 2
        case .HKDF_SHA512: kdfID = 3
        }
        let aeadID: Int
        switch aead {
        case .AES_GCM_128: aeadID = 1
        case .AES_GCM_256: aeadID = 2
        case .chaChaPoly: aeadID = 3
        case .exportOnly: aeadID = 0xffff
        }
        return Data("HPKE".utf8) + bigEndian(kem.identifier, 2) + bigEndian(kdfID, 2) + bigEndian(aeadID, 2)
    }
    var keySize: Int {
        switch aead {
        case .AES_GCM_128: return 16
        case .AES_GCM_256, .chaChaPoly: return 32
        case .exportOnly: return 0
        }
    }
}

private struct Context: Sendable {
    let suite: HPKE.Ciphersuite
    let kdf: LabeledKDF
    let key: SymmetricKey
    let baseNonce: Data
    let exporterSecret: Data
    var sequence: UInt64 = 0

    // KeySchedule(), RFC 9180 section 5.1.
    init(suite: HPKE.Ciphersuite, mode: UInt8, sharedSecret: Data, info: Data, psk: Data, pskID: Data) {
        let kdf = LabeledKDF(hash: suite.kdf, suite: suite.identifier)
        var context = Data([mode])
        context += kdf.extract(salt: Data(), "psk_id_hash", pskID)
        context += kdf.extract(salt: Data(), "info_hash", info)
        let secret = kdf.extract(salt: sharedSecret, "secret", psk)
        self.suite = suite
        self.kdf = kdf
        if suite.aead == .exportOnly {
            key = SymmetricKey(data: Data())
            baseNonce = Data()
        } else {
            key = kdf.expand(secret, "key", context, suite.keySize)
            baseNonce = kdf.expand(secret, "base_nonce", context, 12).withUnsafeBytes { Data($0) }
        }
        exporterSecret = kdf.expand(secret, "exp", context, kdf.outputSize).withUnsafeBytes { Data($0) }
    }

    mutating func open(_ input: Data, aad: Data) throws -> Data {
        guard suite.aead != .exportOnly else { throw HPKE.Errors.exportOnlyMode }
        guard input.count >= 16 else { throw HPKE.Errors.ciphertextTooShort }
        guard sequence < UInt64.max else { throw HPKE.Errors.outOfRangeSequenceNumber }
        var nonce = [UInt8](baseNonce)
        for index in 0..<8 { nonce[11 - index] ^= UInt8(truncatingIfNeeded: sequence >> (index * 8)) }
        let ciphertext = input.dropLast(16), tag = input.suffix(16)
        let plain: Data
        if suite.aead == .chaChaPoly {
            let box = try ChaChaPoly.SealedBox(nonce: ChaChaPoly.Nonce(data: nonce), ciphertext: ciphertext, tag: tag)
            plain = try ChaChaPoly.open(box, using: key, authenticating: aad)
        } else {
            let box = try AES.GCM.SealedBox(nonce: AES.GCM.Nonce(data: nonce), ciphertext: ciphertext, tag: tag)
            plain = try AES.GCM.open(box, using: key, authenticating: aad)
        }
        sequence += 1   // only an authenticated message consumes a sequence number
        return plain
    }

    func export(_ context: Data, _ count: Int) throws -> SymmetricKey {
        guard count > 0, count <= 255 * kdf.outputSize else { throw HPKE.Errors.inconsistentParameters }
        return kdf.expand(exporterSecret, "sec", context, count)
    }
}

extension HPKE {
    public struct Recipient: Sendable {
        private var context: Context

        public init<SK: HPKEDiffieHellmanPrivateKey>(privateKey: SK, ciphersuite: Ciphersuite, info: Data,
                                                     encapsulatedKey: Data) throws {
            try self.init(privateKey, ciphersuite, info, encapsulatedKey, mode: 0, psk: Data(), pskID: Data(),
                          sender: nil)
        }

        public init<SK: HPKEDiffieHellmanPrivateKey>(privateKey: SK, ciphersuite: Ciphersuite, info: Data,
                                                     encapsulatedKey: Data, presharedKey psk: SymmetricKey,
                                                     presharedKeyIdentifier pskID: Data) throws {
            try self.init(privateKey, ciphersuite, info, encapsulatedKey, mode: 1,
                          psk: psk.withUnsafeBytes { Data($0) }, pskID: pskID, sender: nil)
        }

        public init<SK: HPKEDiffieHellmanPrivateKey>(privateKey: SK, ciphersuite: Ciphersuite, info: Data,
                                                     encapsulatedKey: Data,
                                                     authenticatedBy authenticationKey: SK.PublicKey) throws {
            try self.init(privateKey, ciphersuite, info, encapsulatedKey, mode: 2, psk: Data(), pskID: Data(),
                          sender: authenticationKey)
        }

        public init<SK: HPKEDiffieHellmanPrivateKey>(privateKey: SK, ciphersuite: Ciphersuite, info: Data,
                                                     encapsulatedKey: Data,
                                                     authenticatedBy authenticationKey: SK.PublicKey,
                                                     presharedKey psk: SymmetricKey,
                                                     presharedKeyIdentifier pskID: Data) throws {
            try self.init(privateKey, ciphersuite, info, encapsulatedKey, mode: 3,
                          psk: psk.withUnsafeBytes { Data($0) }, pskID: pskID, sender: authenticationKey)
        }

        // Decap() / AuthDecap() of DHKEM, RFC 9180 section 4.1.
        private init<SK: HPKEDiffieHellmanPrivateKey>(
            _ privateKey: SK, _ suite: Ciphersuite, _ info: Data, _ encapsulated: Data, mode: UInt8,
            psk: Data, pskID: Data, sender: SK.PublicKey?
        ) throws {
            guard (mode == 1 || mode == 3) == (!psk.isEmpty && !pskID.isEmpty) else {
                throw Errors.inconsistentPSKInputs
            }
            let kem = suite.kem
            let ephemeral = try SK.PublicKey(encapsulated, kem: kem)
            var shared = try privateKey.sharedSecretFromKeyAgreement(with: ephemeral).withUnsafeBytes { Data($0) }
            var kemContext = encapsulated
            kemContext += try privateKey.publicKey.hpkeRepresentation(kem: kem)
            if let sender {
                shared += try privateKey.sharedSecretFromKeyAgreement(with: sender).withUnsafeBytes { Data($0) }
                kemContext += try sender.hpkeRepresentation(kem: kem)
            }
            let kdf = LabeledKDF(hash: kem.hash, suite: Data("KEM".utf8) + bigEndian(kem.identifier, 2))
            let prk = kdf.extract(salt: Data(), "eae_prk", shared)
            let secret = kdf.expand(prk, "shared_secret", kemContext, kdf.outputSize).withUnsafeBytes { Data($0) }
            context = Context(suite: suite, mode: mode, sharedSecret: secret, info: info, psk: psk, pskID: pskID)
        }

        public mutating func open<C: DataProtocol, AD: DataProtocol>(_ ciphertext: C,
                                                                     authenticating aad: AD) throws -> Data {
            try context.open(Data(ciphertext), aad: Data(aad))
        }

        public mutating func open<C: DataProtocol>(_ ciphertext: C) throws -> Data {
            try context.open(Data(ciphertext), aad: Data())
        }

        public func exportSecret<Context: DataProtocol>(context exporter: Context,
                                                        outputByteCount: Int) throws -> SymmetricKey {
            try context.export(Data(exporter), outputByteCount)
        }
    }
}
