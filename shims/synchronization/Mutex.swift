import Darwin

@frozen
public struct _Cell<Value> {
  @usableFromInline var storage: Value
  init(_ value: Value) { self.storage = value }
}

@frozen
public struct _MutexHandle {
  @usableFromInline var lock: os_unfair_lock
  init() { self.lock = os_unfair_lock() }
}

@frozen
public struct Mutex<Value> {
  @usableFromInline var handle: _MutexHandle
  @usableFromInline var value: _Cell<Value>
  public init(_ initialValue: Value) {
    self.handle = _MutexHandle()
    self.value = _Cell(initialValue)
  }
}
