import SwiftUI
import ObjectiveC

// The new frozen wrapper is (Storage, optional location). State<Storage>
// has that same layout on iOS 16 and participates in its property buffer.
@frozen public struct EncLazyState<Value>: DynamicProperty {
    public enum Storage: @unchecked Sendable {
        case thunk(() -> Value)
        case value(Value)

        var read: Value {
            get {
                switch self {
                case .thunk(let get): return get()
                case .value(let value): return value
                }
            }
            set { self = .value(newValue) }
        }
    }

    internal var _storage: Storage
    internal var _location: AnyObject?

    private var state: State<Storage> {
        unsafeBitCast((_storage, _location), to: State<Storage>.self)
    }

    public static func _makeProperty<V>(in buffer: inout _DynamicPropertyBuffer,
                                        container: _GraphValue<V>, fieldOffset: Int, inputs: inout _GraphInputs) {
        State<Storage>._makeProperty(in: &buffer, container: container, fieldOffset: fieldOffset, inputs: &inputs)
    }

    public init(initialValue thunk: @escaping () -> Value) {
        let box = Deferred(thunk)
        _storage = .thunk { box.value }
        _location = nil
    }

    public var wrappedValue: Value {
        get {
            let value = state.wrappedValue.read
            if let location = _location {
                let reader = viewReader()
                if reader != 0 {
                    if signals[reader]?.location == nil {
                        let signal = Signal(location: location)
                        let fallback = _storage
                        signal.send = { [weak location] in
                            guard let location else { return }
                            let native = unsafeBitCast((fallback, Optional(location)), to: State<Storage>.self)
                            let stored = native.wrappedValue
                            switch stored {
                            case .value(let value): native.wrappedValue = .thunk { value }
                            case .thunk(let get): native.wrappedValue = .value(get())
                            }
                        }
                        signals[reader] = signal
                        registerLifetime(location, reader: reader)
                    }
                }
            }
            return value
        }
        nonmutating set {
            state.wrappedValue = .value(newValue)
        }
    }

    public var projectedValue: Binding<Value> {
        // A value can contain an observable reference, even when wrapped
        // in an Optional or a struct. Route nontrivial values through
        // wrappedValue so a child registers in-place model mutations.
        if !_isPOD(Value.self) {
            return Binding(get: { wrappedValue }, set: { wrappedValue = $0 })
        }
        // Let SwiftUI reuse the native state projection across parent
        // updates. A closure binding creates a fresh location on each read
        // and causes unchanged children to reevaluate their bodies.
        return state.projectedValue[dynamicMember: \.read]
    }
}

private final class Deferred<Value> {
    private var storage: EncLazyState<Value>.Storage
    init(_ thunk: @escaping () -> Value) { storage = .thunk(thunk) }
    var value: Value {
        switch storage {
        case .value(let value): return value
        case .thunk(let get):
            let result = get()
            storage = .value(result)
            return result
        }
    }
}

@_silgen_name("encoreViewReader") private func viewReader() -> UInt64
private final class Signal {
    weak var location: AnyObject?
    var send: (() -> Void)?
    init(location: AnyObject) { self.location = location }
}
private var signals: [UInt64: Signal] = [:]

// Keep the initial value only while the native state location is alive.
// The location can serve multiple graph readers, and its final release
// can occur off the main thread. Dispose of callbacks on the main queue
// after weak references have cleared. A reused reader must stay intact.
private var lifetimeKey: UInt8 = 0
private final class LocationLifetime {
    var readers = Set<UInt64>()
    deinit {
        let pending = readers
        DispatchQueue.main.async {
            for reader in pending where signals[reader]?.location == nil {
                signals.removeValue(forKey: reader)
            }
        }
    }
}

private func registerLifetime(_ location: AnyObject, reader: UInt64) {
    if let token = objc_getAssociatedObject(location, &lifetimeKey) as? LocationLifetime {
        token.readers.insert(reader)
    } else {
        let token = LocationLifetime()
        token.readers.insert(reader)
        objc_setAssociatedObject(location, &lifetimeKey, token, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
    }
}

@_cdecl("encoreSignalForView")
public func signalForView(_ reader: UInt64) -> Bool {
    guard let signal = signals.removeValue(forKey: reader), signal.location != nil else { return false }
    signal.send?()
    return true
}
