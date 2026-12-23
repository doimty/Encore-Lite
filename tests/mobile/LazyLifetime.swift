import SwiftUI
import UIKit
import Observation

private final class Token: Observable {
    private let registrar = ObservationRegistrar()
    private var storage = 0
    var number: Int {
        get {
            registrar.access(self, keyPath: \.number)
            return storage
        }
        set { registrar.withMutation(of: self, keyPath: \.number) { storage = newValue } }
    }
}
private final class Tracker {
    var created = 0
    var reads = 0
    var last = -1
    weak var token: Token?
    func make() -> Token {
        created += 1
        let value = Token()
        token = value
        return value
    }
}

private struct ProjectedModel: View {
    @Binding var token: Token
    let tracker: Tracker
    var body: some View {
        let number = token.number
        let _ = tracker.last = number
        let _ = tracker.reads += 1
        return Text(String(number))
    }
}

private struct OptionalModel: View {
    @Binding var token: Token?
    let tracker: Tracker
    var body: some View {
        let number = token?.number ?? -1
        let _ = tracker.last = number
        let _ = tracker.reads += 1
        return Text(String(number))
    }
}

private enum Access { case direct, binding, optional }

private struct Sample: View {
    let tracker: Tracker
    let tick: Int
    let projected: Access
    private var optional: LazyState<Token?>
    private var value: LazyState<Token>
    init(_ tracker: Tracker, _ tick: Int, projected: Access) {
        self.projected = projected
        self.tracker = tracker
        self.tick = tick
        optional = LazyState(initialValue: { tracker.make() })
        value = LazyState(initialValue: { tracker.make() })
    }
    var body: some View {
        if projected == .optional {
            OptionalModel(token: optional.projectedValue, tracker: tracker)
        } else if projected == .binding {
            ProjectedModel(token: value.projectedValue, tracker: tracker)
        } else {
            let current = value.wrappedValue
            let _ = check(current)
            Text(String(tick))
        }
    }
    private func check(_ current: Token) {
        precondition(tracker.token === current)
        tracker.reads += 1
        tracker.last = current.number
    }
}

private final class ProjectionTracker {
    var bindings: [Binding<Int>] = []
    var samples: [Int] = []
    var childReads = 0
}

private struct ProjectedChild: View {
    @Binding var number: Int
    let tracker: ProjectionTracker
    var body: some View {
        let _ = tracker.childReads += 1
        return Text(String(number))
    }
}

private struct ProjectedParent: View {
    let tracker: ProjectionTracker
    let tick: Int
    private var number = LazyState<Int>(initialValue: { 42 })
    init(_ tracker: ProjectionTracker, _ tick: Int) {
        self.tracker = tracker
        self.tick = tick
    }
    var body: some View {
        let binding = number.projectedValue
        let _ = tracker.bindings.append(binding)
        let _ = tracker.samples.append(number.wrappedValue)
        return VStack {
            Text(String(tick))
            ProjectedChild(number: binding, tracker: tracker)
        }
    }
}

@main struct LazyLifetime {
    @MainActor private static func projection() {
        let tracker = ProjectionTracker()
        let host = UIHostingController(rootView: ProjectedParent(tracker, 0))
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        window.rootViewController = host
        window.isHidden = false
        func drain() {
            host.view.layoutIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.08))
        }
        drain()
        let initial = tracker.childReads
        for tick in 1...8 {
            host.rootView = ProjectedParent(tracker, tick)
            drain()
        }
        let repeated = tracker.childReads - initial
        print("Projected child extra reads", repeated, "parent samples", tracker.samples.count)
        guard tracker.samples.count >= 9, tracker.samples.allSatisfy({ $0 == 42 }) else { exit(3) }
        tracker.bindings.first?.wrappedValue = 71
        drain()
        guard tracker.samples.last == 71, tracker.bindings.last?.wrappedValue == 71,
              tracker.childReads > initial + repeated else { exit(4) }
        window.isHidden = true
        window.rootViewController = nil
        guard repeated == 0 else { exit(5) }
    }

    @MainActor private static func mount(_ tracker: Tracker, updates: Int, projected: Access) {
        let sample = Sample(tracker, 0, projected: projected)
        precondition(tracker.created == 0)
        let host = UIHostingController(rootView: sample)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        window.rootViewController = host
        window.isHidden = false
        for tick in 1...3 {
            host.view.layoutIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
            host.rootView = Sample(tracker, tick, projected: projected)
        }
        for index in 0..<updates {
            let number = index + 1
            tracker.token?.number = number
            let deadline = ProcessInfo.processInfo.systemUptime + 2
            while tracker.last != number && ProcessInfo.processInfo.systemUptime < deadline {
                RunLoop.main.run(until: Date().addingTimeInterval(0.02))
            }
            guard tracker.last == number else {
                print("Lazy state projection", projected, "missed", number, "last", tracker.last)
                exit(2)
            }
        }
        window.isHidden = true
        window.rootViewController = nil
    }

    @MainActor static func main() {
        projection()
        // The no-write case leaves a pending signal throughout the lifetime
        // of the view. Repeatedly exercise disposal and registration together.
        var trackers: [Tracker] = []
        for (updates, projected) in [(0, Access.direct), (4, .direct), (0, .direct), (4, .direct), (4, .binding), (4, .optional)] {
            let tracker = Tracker()
            trackers.append(tracker)
            autoreleasepool { mount(tracker, updates: updates, projected: projected) }
        }
        RunLoop.main.run(until: Date().addingTimeInterval(0.75))
        for tracker in trackers {
            print("Lazy state created", tracker.created, "reads", tracker.reads, "released", tracker.token == nil)
            guard tracker.created == 1, tracker.reads >= 2, tracker.token == nil else { exit(1) }
        }
    }
}
