import Darwin

internal final class _ManagedCriticalState<State>: @unchecked Sendable {
  private let lock: UnsafeMutablePointer<os_unfair_lock>
  private var state: State

  internal init(_ initial: State) {
    lock = UnsafeMutablePointer<os_unfair_lock>.allocate(capacity: 1)
    lock.initialize(to: os_unfair_lock())
    state = initial
  }

  deinit {
    lock.deinitialize(count: 1)
    lock.deallocate()
  }

  internal var id: ObjectIdentifier {
    return ObjectIdentifier(self)
  }

  internal func withCriticalRegion<R>(
    _ critical: (inout State) throws -> R
  ) rethrows -> R {
    os_unfair_lock_lock(lock)
    defer { os_unfair_lock_unlock(lock) }
    return try critical(&state)
  }
}
