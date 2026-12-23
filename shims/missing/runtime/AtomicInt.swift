// Synchronization declarations missing from the iOS 16 libswiftSynchronization we ship: Int and
// UnsafeMutablePointer atomics, the 32 and 128 bit storage types, and AtomicLazyReference.
//
// Not a unit of the compat library: compile it together with shims/synchronization/*.swift as module
// Synchronization (scripts/build_synchronization.py), like the UInt64 and Bool conformances there, so the
// witness tables refer to that library's AtomicRepresentable protocol. Needs, besides that script's flags:
//   -enable-experimental-feature RawLayout -enable-experimental-feature BuiltinModule

import Builtin

extension Int: AtomicRepresentable {
    public typealias AtomicRepresentation = _Atomic64BitStorage
    public static func encodeAtomicRepresentation(_ value: Int) -> AtomicRepresentation {
        AtomicRepresentation(bits: UInt64(bitPattern: Int64(value)))
    }
    public static func decodeAtomicRepresentation(_ storage: AtomicRepresentation) -> Int {
        Int(Int64(bitPattern: storage.bits))
    }
}

extension UnsafeMutablePointer: AtomicRepresentable where Pointee: ~Copyable {
    public typealias AtomicRepresentation = _Atomic64BitStorage
    public static func encodeAtomicRepresentation(_ value: consuming UnsafeMutablePointer<Pointee>)
        -> _Atomic64BitStorage {
        _Atomic64BitStorage(bits: UInt64(UInt(bitPattern: value)))
    }
    public static func decodeAtomicRepresentation(_ storage: consuming _Atomic64BitStorage)
        -> UnsafeMutablePointer<Pointee> {
        UnsafeMutablePointer<Pointee>(bitPattern: UInt(storage.bits))!   // only non-null pointers are stored
    }
}

// Same size and alignment as Apple's Builtin.Int32 / Builtin.Int128 storage.
@frozen public struct _Atomic32BitStorage: BitwiseCopyable {
    @usableFromInline var bits: UInt32
}

@frozen @_alignment(16) public struct _Atomic128BitStorage: BitwiseCopyable {
    @usableFromInline var low: UInt64
    @usableFromInline var high: UInt64
}

// One word holding a retained instance, or zero. @_rawLayout makes the type address-only, as Apple's is (its
// Atomic is raw layout): init() returns through x8 and load() / deinit take self by address. A plain stored
// property would compile to the same symbol names with a different calling convention.
// Clients usually inline init() and storeIfNil is not provided (no app imports it); load() is the entry point.
@frozen @_rawLayout(like: _Atomic64BitStorage)
public struct AtomicLazyReference<Instance: AnyObject>: ~Copyable {
    public init() {
        Builtin.atomicstore_monotonic_Int64(Builtin.addressOfRawLayout(self), Builtin.zeroInitializer())
    }

    deinit {
        let bits = UInt(Builtin.atomicload_acquire_Int64(Builtin.addressOfRawLayout(self)))
        if let instance = UnsafeRawPointer(bitPattern: bits) {
            Unmanaged<Instance>.fromOpaque(instance).release()
        }
    }

    public func load() -> Instance? {
        let bits = UInt(Builtin.atomicload_acquire_Int64(Builtin.addressOfRawLayout(self)))
        guard let instance = UnsafeRawPointer(bitPattern: bits) else { return nil }
        return Unmanaged<Instance>.fromOpaque(instance).takeUnretainedValue()
    }
}
