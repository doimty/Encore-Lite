// KeyframeAnimator and PhaseAnimator on iOS 16, driven by state changes and a frame-rate task.
// Neither changes layout: the body is exactly the app's content.
import SwiftUI
import QuartzCore

// A type-erased Equatable trigger for iOS 16's onChange.
struct EncoreTrigger: Equatable {
    let value: Any
    let equals: (Any) -> Bool
    init<T: Equatable>(_ value: T) {
        self.value = value
        equals = { ($0 as? T) == value }
    }
    static func == (lhs: Self, rhs: Self) -> Bool { lhs.equals(rhs.value) }
}

@available(iOS 17.0, *)
nonisolated public struct KeyframeAnimator<Value, KeyframePath: Keyframes, Content: View>: View where Value == KeyframePath.Value {
    let initialValue: Value
    let trigger: EncoreTrigger
    let content: (Value) -> Content
    let keyframes: (Value) -> KeyframePath

    // Spelled out: the SDK's @State is a macro the command line tools cannot expand.
    private var _current: State<Value?>
    private var _running: State<Task<Void, Never>?>
    private var current: Value? {
        get { _current.wrappedValue }
        nonmutating set { _current.wrappedValue = newValue }
    }
    private var running: Task<Void, Never>? {
        get { _running.wrappedValue }
        nonmutating set { _running.wrappedValue = newValue }
    }

    nonisolated public init(initialValue: Value, trigger: some Equatable,
                            @ViewBuilder content: @escaping (Value) -> Content,
                            @KeyframesBuilder<Value> keyframes: @escaping (Value) -> KeyframePath) {
        self.initialValue = initialValue
        self.trigger = EncoreTrigger(trigger)
        self.content = content
        self.keyframes = keyframes
        _current = State(initialValue: nil)
        _running = State(initialValue: nil)
    }

    @MainActor public var body: some View {
        content(current ?? initialValue)
            .onChange(of: trigger) { _ in play() }
            .onDisappear { running?.cancel() }
    }

    @MainActor private func play() {
        running?.cancel()
        let from = current ?? initialValue
        let timeline = KeyframeTimeline(initial: from, tracks: keyframes(from)._encoreTracks)
        let duration = timeline.duration
        guard duration > 0 else { return }
        running = Task { @MainActor in
            let start = CACurrentMediaTime()
            while !Task.isCancelled {
                let elapsed = CACurrentMediaTime() - start
                current = timeline.value(time: min(elapsed, duration))
                if elapsed >= duration { break }
                try? await Task.sleep(nanoseconds: 16_000_000)
            }
        }
    }
}

@available(iOS 17.0, *)
nonisolated public struct PhaseAnimator<Phase: Equatable, Content: View>: View {
    let phases: [Phase]
    let trigger: EncoreTrigger
    let content: (Phase) -> Content
    let animation: (Phase) -> Animation?

    private var _index: State<Int>
    private var _running: State<Task<Void, Never>?>
    private var index: Int {
        get { _index.wrappedValue }
        nonmutating set { _index.wrappedValue = newValue }
    }
    private var running: Task<Void, Never>? {
        get { _running.wrappedValue }
        nonmutating set { _running.wrappedValue = newValue }
    }

    public init<Phases: Sequence>(_ phases: Phases, trigger: some Equatable,
                                  @ViewBuilder content: @escaping (Phase) -> Content,
                                  animation: @escaping (Phase) -> Animation? = { _ in .default })
        where Phase == Phases.Element {
        self.phases = Array(phases)
        self.trigger = EncoreTrigger(trigger)
        self.content = content
        self.animation = animation
        _index = State(initialValue: 0)
        _running = State(initialValue: nil)
    }

    @MainActor public var body: some View {
        // Apple traps on an empty sequence; show nothing instead.
        Group {
            if !phases.isEmpty { content(phases[min(index, phases.count - 1)]) }
        }
        .onChange(of: trigger) { _ in play() }
        .onDisappear { running?.cancel() }
    }

    // One pass through the phases and back to the first. Animation durations cannot be read, so each
    // step is given the default animation's 0.35 seconds.
    @MainActor private func play() {
        running?.cancel()
        guard phases.count > 1 else { return }
        running = Task { @MainActor in
            for step in Array(1..<phases.count) + [0] {
                if Task.isCancelled { return }
                withAnimation(animation(phases[step])) { index = step }
                try? await Task.sleep(nanoseconds: 350_000_000)
            }
        }
    }
}
