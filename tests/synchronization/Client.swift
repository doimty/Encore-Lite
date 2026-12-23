// Compile against the SDK's iOS 18 declarations, independently from the backport.
import Synchronization

// Keep this generic to exercise the protocol witness and its associated type.
@inline(never)
@_optimize(none)
func roundTrip<T: AtomicRepresentable>(_ value: consuming T) -> T {
    T.decodeAtomicRepresentation(T.encodeAtomicRepresentation(value))
}

final class Register {
    let count = Atomic<UInt64>(0)
    let latch = Atomic<Bool>(false)
    let mutex = Mutex<UInt64>(0)
}

@_cdecl("makeRegister")
public func makeRegister() -> UnsafeMutableRawPointer {
    Unmanaged.passRetained(Register()).toOpaque()
}

@_cdecl("exercise")
public func exercise(_ pointer: UnsafeMutableRawPointer) {
    let reg = Unmanaged<Register>.fromOpaque(pointer).takeUnretainedValue()
    for _ in 0..<10000 {
        reg.count.wrappingAdd(1, ordering: .relaxed)
        reg.mutex.withLock { $0 &+= 1 }
    }
}

@_cdecl("verify")
public func verify(_ pointer: UnsafeMutableRawPointer) -> Int32 {
    let reg = Unmanaged<Register>.fromOpaque(pointer).takeRetainedValue()
    guard roundTrip(UInt64.max) == UInt64.max,
          roundTrip(true), !roundTrip(false),
          MemoryLayout<Atomic<UInt64>>.stride == 8,
          MemoryLayout<Atomic<Bool>>.stride == 1,
          reg.count.load(ordering: .acquiring) == 40000,
          reg.mutex.withLock({ $0 }) == 40000,
          reg.count.exchange(9, ordering: .acquiringAndReleasing) == 40000,
          reg.count.load(ordering: .relaxed) == 9,
          !reg.latch.exchange(true, ordering: .sequentiallyConsistent),
          reg.latch.load(ordering: .relaxed) else { return 1 }
    return 0
}
