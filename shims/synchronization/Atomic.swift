// ABI for client-compiled atomic operations. The Swift standard library emits
// the operations into the client. The backing word must be the entire value,
// with the same size and alignment as the associated representation.
public protocol AtomicRepresentable {
    associatedtype AtomicRepresentation: BitwiseCopyable
    static func encodeAtomicRepresentation(_ value: consuming Self) -> AtomicRepresentation
    static func decodeAtomicRepresentation(_ storage: consuming AtomicRepresentation) -> Self
}

@frozen
@_staticExclusiveOnly
public struct Atomic<Value: AtomicRepresentable>: ~Copyable {
    @usableFromInline
    internal var storage: Value.AtomicRepresentation

    @inlinable
    public init(_ initial: consuming Value) {
        storage = Value.encodeAtomicRepresentation(initial)
    }

    @inlinable
    deinit {
        _ = Value.decodeAtomicRepresentation(storage)
    }
}

extension Atomic: @unchecked Sendable where Value: Sendable {}
