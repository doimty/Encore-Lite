// On arm64 these words have the same alignment and bit layout as their
// corresponding scalar inputs. The client emits the atomic instructions.
@frozen public struct _Atomic64BitStorage: BitwiseCopyable {
    @usableFromInline var bits: UInt64
}

@frozen public struct _Atomic8BitStorage: BitwiseCopyable {
    @usableFromInline var bits: UInt8
}

extension UInt64: AtomicRepresentable {
    public typealias AtomicRepresentation = _Atomic64BitStorage
    public static func encodeAtomicRepresentation(_ value: UInt64) -> AtomicRepresentation {
        AtomicRepresentation(bits: value)
    }
    public static func decodeAtomicRepresentation(_ storage: AtomicRepresentation) -> UInt64 {
        storage.bits
    }
}

extension Bool: AtomicRepresentable {
    public typealias AtomicRepresentation = _Atomic8BitStorage
    public static func encodeAtomicRepresentation(_ value: Bool) -> AtomicRepresentation {
        AtomicRepresentation(bits: value ? 1 : 0)
    }
    public static func decodeAtomicRepresentation(_ storage: AtomicRepresentation) -> Bool {
        storage.bits & 1 == 1
    }
}
