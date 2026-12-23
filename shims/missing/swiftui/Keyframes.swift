// iOS 17 keyframe animation on iOS 16. The value types are resolved into timed segments and interpolated with
// each value's animatableData, so KeyframeTimeline and KeyframeAnimator produce real in-between values.
//
// Module SwiftUI (module-abi-name): these types mangle as Apple's.
import SwiftUI

@available(iOS 17.0, *)
public struct EncoreSegment<Value: Animatable> {
    enum Kind {
        case move
        case linear(UnitCurve)
        case cubic(start: Value?, end: Value?)
        case spring(Spring, start: Value?)
    }
    let kind: Kind
    let to: Value
    let duration: Double

    func value(from: Value, at time: Double) -> Value {
        if time >= duration { return to }
        let start = from.animatableData
        var delta = to.animatableData
        delta -= start
        let p = duration > 0 ? max(0, time / duration) : 1
        var offset: Value.AnimatableData
        switch kind {
        case .move:
            return to
        case .linear(let curve):
            offset = delta
            offset.scale(by: curve.value(at: p))
        case .cubic(let first, let last):
            // Hermite basis; velocities are in value units per second.
            offset = delta
            offset.scale(by: p * p * (3 - 2 * p))
            if let first {
                var v = first.animatableData
                v.scale(by: duration * p * (1 - p) * (1 - p))
                offset += v
            }
            if let last {
                var v = last.animatableData
                v.scale(by: duration * p * p * (p - 1))
                offset += v
            }
        case .spring(let spring, let velocity):
            offset = spring.value(target: delta, initialVelocity: velocity?.animatableData ?? .zero, time: time)
        }
        offset += start
        var result = from
        result.animatableData = offset
        return result
    }
}

// MARK: - Track content

@available(iOS 17.0, *)
public protocol KeyframeTrackContent<Value> {
    associatedtype Value: Animatable
    var _encoreSegments: [EncoreSegment<Value>] { get }
}

@available(iOS 17.0, *)
extension KeyframeTrackContent {
    public var _encoreSegments: [EncoreSegment<Value>] { [] }
}

@available(iOS 17.0, *)
public struct LinearKeyframe<Value: Animatable>: KeyframeTrackContent {
    let segment: EncoreSegment<Value>
    public init(_ to: Value, duration: TimeInterval, timingCurve: UnitCurve = .linear) {
        segment = EncoreSegment(kind: .linear(timingCurve), to: to, duration: max(0, duration))
    }
    public var _encoreSegments: [EncoreSegment<Value>] { [segment] }
}

@available(iOS 17.0, *)
public struct CubicKeyframe<Value: Animatable>: KeyframeTrackContent {
    let segment: EncoreSegment<Value>
    public init(_ to: Value, duration: TimeInterval, startVelocity: Value? = nil, endVelocity: Value? = nil) {
        segment = EncoreSegment(kind: .cubic(start: startVelocity, end: endVelocity), to: to, duration: max(0, duration))
    }
    public var _encoreSegments: [EncoreSegment<Value>] { [segment] }
}

@available(iOS 17.0, *)
public struct SpringKeyframe<Value: Animatable>: KeyframeTrackContent {
    let segment: EncoreSegment<Value>
    public init(_ to: Value, duration: TimeInterval? = nil, spring: Spring = Spring(), startVelocity: Value? = nil) {
        segment = EncoreSegment(kind: .spring(spring, start: startVelocity), to: to,
                                duration: max(0, duration ?? spring.duration))
    }
    public var _encoreSegments: [EncoreSegment<Value>] { [segment] }
}

@available(iOS 17.0, *)
public struct MoveKeyframe<Value: Animatable>: KeyframeTrackContent {
    let segment: EncoreSegment<Value>
    public init(_ to: Value) { segment = EncoreSegment(kind: .move, to: to, duration: 0) }
    public var _encoreSegments: [EncoreSegment<Value>] { [segment] }
}

@available(iOS 17.0, *)
struct EncoreTrackPair<First: KeyframeTrackContent, Second: KeyframeTrackContent>: KeyframeTrackContent
    where First.Value == Second.Value {
    let first: First
    let second: Second
    typealias Value = First.Value
    var _encoreSegments: [EncoreSegment<First.Value>] {
        first._encoreSegments + second._encoreSegments
    }
}

@available(iOS 17.0, *)
@resultBuilder
public struct KeyframeTrackContentBuilder<Value: Animatable> {
    public static func buildExpression<K: KeyframeTrackContent>(_ expression: K) -> K where Value == K.Value {
        expression
    }
    public static func buildPartialBlock<K: KeyframeTrackContent>(first: K) -> K where Value == K.Value { first }
    public static func buildPartialBlock(accumulated: some KeyframeTrackContent<Value>,
                                         next: some KeyframeTrackContent<Value>) -> some KeyframeTrackContent<Value> {
        EncoreTrackPair(first: accumulated, second: next)
    }
    public static func buildEither<First: KeyframeTrackContent, Second: KeyframeTrackContent>(first component: First)
        -> Conditional<Value, First, Second> where Value == First.Value, First.Value == Second.Value {
        Conditional(.first(component))
    }
    public static func buildEither<First: KeyframeTrackContent, Second: KeyframeTrackContent>(second component: Second)
        -> Conditional<Value, First, Second> where Value == First.Value, First.Value == Second.Value {
        Conditional(.second(component))
    }
}

@available(iOS 17.0, *)
extension KeyframeTrackContentBuilder {
    public struct Conditional<ConditionalValue, First: KeyframeTrackContent, Second: KeyframeTrackContent>:
        KeyframeTrackContent where ConditionalValue == First.Value, First.Value == Second.Value {
        public typealias Value = ConditionalValue
        enum Storage { case first(First), second(Second) }
        let storage: Storage
        init(_ storage: Storage) { self.storage = storage }
        public var _encoreSegments: [EncoreSegment<ConditionalValue>] {
            switch storage {
            case .first(let value): return value._encoreSegments
            case .second(let value): return value._encoreSegments
            }
        }
    }
}

// MARK: - Keyframes

@available(iOS 17.0, *)
public struct EncoreTrack<Root> {
    let duration: Double
    /// Writes this track's value at `time` into `root`, starting from the value `initial` holds.
    let apply: (_ root: inout Root, _ initial: Root, _ time: Double) -> Void
}

@available(iOS 17.0, *)
public protocol Keyframes<Value> {
    associatedtype Value
    var _encoreTracks: [EncoreTrack<Value>] { get }
}

@available(iOS 17.0, *)
extension Keyframes {
    public var _encoreTracks: [EncoreTrack<Value>] { [] }
}

// The generic parameter Apple calls Value is the track's value; Keyframes.Value is the root.
@available(iOS 17.0, *)
public struct KeyframeTrack<Root, TrackValue, Content: KeyframeTrackContent>: Keyframes where TrackValue == Content.Value {
    public typealias Value = Root
    let keyPath: WritableKeyPath<Root, TrackValue>?
    let content: Content

    public init(_ keyPath: WritableKeyPath<Root, TrackValue>,
                @KeyframeTrackContentBuilder<TrackValue> content: () -> Content) {
        self.keyPath = keyPath
        self.content = content()
    }

    // buildFinalResult: a track over the whole value.
    init(whole content: Content) {
        keyPath = nil
        self.content = content
    }

    public var _encoreTracks: [EncoreTrack<Root>] {
        let segments = content._encoreSegments
        let keyPath = self.keyPath
        return [EncoreTrack(duration: segments.reduce(0) { $0 + $1.duration }) { root, initial, time in
            var current: Content.Value
            if let keyPath { current = initial[keyPath: keyPath] }
            else { current = initial as! Content.Value }
            var remaining = time
            for segment in segments {
                if remaining < segment.duration {
                    current = segment.value(from: current, at: remaining)
                    break
                }
                current = segment.to
                remaining -= segment.duration
            }
            if let keyPath { root[keyPath: keyPath] = current }
            else { root = current as! Root }
        }]
    }
}

@available(iOS 17.0, *)
struct EncoreKeyframePair<First: Keyframes, Second: Keyframes>: Keyframes where First.Value == Second.Value {
    typealias Value = First.Value
    let first: First
    let second: Second
    var _encoreTracks: [EncoreTrack<First.Value>] {
        first._encoreTracks + second._encoreTracks
    }
}

@available(iOS 17.0, *)
@resultBuilder
public struct KeyframesBuilder<Value> {
    public static func buildExpression<K: KeyframeTrackContent>(_ expression: K) -> K where Value == K.Value {
        expression
    }
    public static func buildPartialBlock<K: KeyframeTrackContent>(first: K) -> K where Value == K.Value { first }
    public static func buildPartialBlock(accumulated: some KeyframeTrackContent<Value>,
                                         next: some KeyframeTrackContent<Value>) -> some KeyframeTrackContent<Value> {
        EncoreTrackPair(first: accumulated, second: next)
    }
    public static func buildFinalResult<Content: KeyframeTrackContent>(_ component: Content)
        -> KeyframeTrack<Value, Value, Content> where Value == Content.Value {
        KeyframeTrack(whole: component)
    }
    public static func buildExpression<Content: Keyframes>(_ expression: Content) -> Content
        where Value == Content.Value { expression }
    public static func buildPartialBlock<Content: Keyframes>(first: Content) -> Content where Value == Content.Value {
        first
    }
    public static func buildPartialBlock(accumulated: some Keyframes<Value>,
                                         next: some Keyframes<Value>) -> some Keyframes<Value> {
        EncoreKeyframePair(first: accumulated, second: next)
    }
    public static func buildFinalResult<Content: Keyframes>(_ component: Content) -> Content
        where Value == Content.Value { component }
}

@available(iOS 17.0, *)
public struct KeyframeTimeline<Value> {
    let initial: Value
    let tracks: [EncoreTrack<Value>]

    public init<K: Keyframes>(initialValue: Value, @KeyframesBuilder<Value> content: () -> K) where Value == K.Value {
        initial = initialValue
        tracks = content()._encoreTracks
    }

    init(initial: Value, tracks: [EncoreTrack<Value>]) {
        self.initial = initial
        self.tracks = tracks
    }

    public var duration: TimeInterval { tracks.map(\.duration).max() ?? 0 }

    public func value(time: Double) -> Value {
        var value = initial
        for track in tracks { track.apply(&value, initial, max(0, time)) }
        return value
    }
}
