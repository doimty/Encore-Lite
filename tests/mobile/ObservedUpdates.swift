import UIKit
import SwiftUI
import Observation

@_silgen_name("encoreTrackHostingLayout")
private func trackHostingLayout(_ view: UIView)

private final class Model: Observable {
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

private struct Counter: View {
    let model: Model
    let other: Model
    let record: (Int) -> Void
    var body: some View {
        let value = model.number + other.number
        return Text(String(value))
            .onAppear { model.number = 1 }
            .onChange(of: value, initial: true) { _, next in
                record(next)
                if next == 1 { model.number = 2 }
            }
    }
}

private struct ReadProbe: View {
    let model: Model
    let tick: Int
    let record: (Int) -> Void

    var body: some View {
        let value = model.number
        let _ = record(value)
        return Text("\(tick) \(value)")
    }
}

@main struct ObservedUpdates {
    @MainActor static func main() {
        do {
            // Repeated reads and writes in one queue turn should leave only
            // the final unconsumed write outstanding.
            // Run before registering the hosting class for layout deferral.
            let source = Model()
            var reads: [Int] = []
            func probe(_ tick: Int) -> ReadProbe {
                ReadProbe(model: source, tick: tick) { reads.append($0) }
            }
            let independent = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
            let burst = UIHostingController(rootView: probe(0))
            independent.rootViewController = burst
            independent.isHidden = false
            burst.view.layoutIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.2))
            reads.removeAll()
            for value in 10...137 {
                source.number = value
                burst.rootView = probe(value)
                burst.view.setNeedsLayout()
                burst.view.layoutIfNeeded()
            }
            source.number = 138
            RunLoop.main.run(until: Date().addingTimeInterval(0.4))
            print("Burst reads", reads.count, "last", reads.last ?? -1)
            guard reads == Array(10...138) else { exit(8) }
            independent.isHidden = true
        }
        let model = Model()
        let other = Model()
        var events: [Int] = []
        let host = UIHostingController(rootView: Counter(model: model, other: other) { events.append($0) })
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        window.rootViewController = host
        window.isHidden = false
        host.view.layoutIfNeeded()
        func wait(for expected: Int) {
            let deadline = ProcessInfo.processInfo.systemUptime + 2
            while events.last != expected && ProcessInfo.processInfo.systemUptime < deadline {
                RunLoop.main.run(until: Date().addingTimeInterval(0.02))
            }
        }
        wait(for: 2)
        print("Mounted changes", events, "model", model.number)
        guard events == [0, 1, 2] else { exit(1) }
        model.number = 3
        wait(for: 3)
        print("Later changes", events)
        guard events == [0, 1, 2, 3] else { exit(2) }
        // Both mutations happen before the next view evaluation.
        // A later change must still be observed by either dependency.
        model.number = 4
        other.number = 10
        wait(for: 14)
        other.number = 20
        wait(for: 24)
        model.number = 5
        wait(for: 25)
        print("Two dependencies", events)
        guard events == [0, 1, 2, 3, 14, 24, 25] else { exit(3) }
        // Exercise the real hosting class after the ordinary untracked case.
        // A mutation during a burst must reach the view after the queue drains.
        trackHostingLayout(host.view)
        for _ in 0..<12 {
            host.view.setNeedsLayout()
            host.view.layoutIfNeeded()
        }
        model.number = 6
        wait(for: 26)
        window.frame.size = CGSize(width: 480, height: 320)
        other.number = 30
        wait(for: 36)
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        print("After repeated layout and resize", events)
        guard events == [0, 1, 2, 3, 14, 24, 25, 26, 36] else { exit(4) }
        let source = Model()
        var reads: [Int] = []
        func probe(_ tick: Int) -> ReadProbe {
            ReadProbe(model: source, tick: tick) { reads.append($0) }
        }
        let mounted = UIHostingController(rootView: probe(0))
        window.rootViewController = mounted
        mounted.view.layoutIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        reads.removeAll()
        // UIKit can satisfy a queued refresh before its callback runs.
        source.number = 7
        mounted.rootView = probe(1)
        mounted.view.setNeedsLayout()
        mounted.view.layoutIfNeeded()
        let synchronous = reads
        RunLoop.main.run(until: Date().addingTimeInterval(0.4))
        print("Re-read before queue drain", synchronous, "after", reads)
        guard synchronous == [7], reads == [7] else { exit(5) }
        // A later write in the very same queue turn still needs delivery.
        source.number = 8
        mounted.rootView = probe(2)
        mounted.view.setNeedsLayout()
        mounted.view.layoutIfNeeded()
        guard reads == [7, 8] else { exit(6) }
        source.number = 9
        RunLoop.main.run(until: Date().addingTimeInterval(0.4))
        print("New write before queue drain", reads)
        guard reads == [7, 8, 9] else { exit(7) }
        withExtendedLifetime(window) {}
    }
}
