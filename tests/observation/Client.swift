// Compile this client with Apple's module declarations. Test the ordinary
// iOS 17 Observation API without linking to a compatibility module directly.
import Observation
import Darwin
import Dispatch

private final class Count: @unchecked Sendable {
    var changes = 0
}

private final class Item: Observable, @unchecked Sendable {
    let registrar = ObservationRegistrar()
    private var storage = 0
    private var otherStorage = 0
    var number: Int {
        get {
            registrar.access(self, keyPath: \.number)
            return storage
        }
        set {
            registrar.withMutation(of: self, keyPath: \.number) { storage = newValue }
        }
    }
    var other: Int {
        get {
            registrar.access(self, keyPath: \.other)
            return otherStorage
        }
        set {
            registrar.willSet(self, keyPath: \.other)
            otherStorage = newValue
            registrar.didSet(self, keyPath: \.other)
        }
    }
}

@main
struct ObservationClient {
    static func main() {
        for i in 0..<128 {
            let item = Item()
            let main = Count()
            let nested = Count()
            let number = withObservationTracking {
                item.number
            } onChange: {
                main.changes += 1
            }
            precondition(number == 0)
            item.other = i + 1
            precondition(main.changes == 0)
            item.number = i + 1
            precondition(main.changes == 1)
            item.number += 1
            precondition(item.number == i + 2 && main.changes == 1)
            withObservationTracking {
                withObservationTracking {
                    _ = item.other
                } onChange: {
                    nested.changes += 1
                }
            } onChange: {
                main.changes += 1
            }
            item.other += 1
            precondition(nested.changes == 1 && main.changes == 2)
            item.other += 1
            precondition(nested.changes == 1 && main.changes == 2)

            // One observation can span several registrars. Mutating a second
            // dependency inside the callback must not re-enter that callback.
            let second = Item()
            let reentrant = Count()
            withObservationTracking {
                _ = item.number
                _ = second.other
            } onChange: {
                reentrant.changes += 1
                if reentrant.changes == 1 { second.other += 1 }
            }
            item.number += 1
            second.other += 1
            if reentrant.changes != 1 {
                print("Unexpected one-shot callback count", reentrant.changes)
                exit(1)
            }

            // Each writer owns its own Item. Only the subscription is shared.
            let concurrent = Count()
            let lock = DispatchSemaphore(value: 1)
            withObservationTracking {
                _ = item.number
                _ = second.other
            } onChange: {
                lock.wait()
                concurrent.changes += 1
                lock.signal()
            }
            DispatchQueue.concurrentPerform(iterations: 2) { writer in
                if writer == 0 { item.number += 1 }
                else { second.other += 1 }
            }
            guard concurrent.changes == 1 else {
                print("Overlapping writers produced", concurrent.changes, "callbacks")
                exit(2)
            }
        }
        print("Observation passed 128 tracking, mutation, nesting, re-entry and concurrent write cycles")
    }
}
