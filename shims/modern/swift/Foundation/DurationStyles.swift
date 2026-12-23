// Foundation seam: iOS 18 additions to Duration.TimeFormatStyle / Duration.UnitsFormatStyle (and their `Attributed`
// variants): dynamic-member lookup into the plain style, DiscreteFormatStyle conformances, `grouping(_:)`.
//
// The discretization maths is swift-foundation 6.4.2's (Duration+Formatting.swift, Duration+Utils.swift,
// Duration+UnitsFormatStyle.swift), ported to iOS 16's public properties.  The few values Apple reads from internal state are
// recovered by reflection (`Mirror`) with a safe fallback.
//
// Known gap: `Duration.TimeFormatStyle.grouping` is a new stored property of iOS 18's struct; iOS 16's layout has no room
// for it, so `grouping(_:)` returns the style unchanged (the default, automatic grouping, only matters for hour counts
// of 1000 and more).
import Foundation

// MARK: Reflection helpers

private func _encoreChildren(_ value: Any) -> [Mirror.Child] { Array(Mirror(reflecting: value).children) }

private func _encoreChild<T>(_ value: Any, as type: T.Type, label: String? = nil) -> T? {
    for child in _encoreChildren(value) {
        if let label, child.label != label { continue }
        if let match = child.value as? T { return match }
    }
    return nil
}

// MARK: Duration maths (Duration+Utils.swift)

private func _encoreAbs(_ duration: Duration) -> Duration {
    duration < .zero ? Duration.zero - duration : duration
}

extension Duration {
    fileprivate func _encoreRounded(increment: Duration, rule: FloatingPointRoundingRule = .toNearestOrEven) -> Duration {
        _encoreRounded(rule, toMultipleOf: increment).value
    }

    fileprivate func _encoreRounded(_ rule: FloatingPointRoundingRule, toMultipleOf increment: Duration) -> (value: Duration, roundsToEven: Bool) {
        let increment = _encoreAbs(increment)
        let (truncated, truncatedCount) = _encoreRoundedTowardZero(toMultipleOf: increment)
        let diffToTruncated = _encoreAbs(_encoreAbs(truncated) - _encoreAbs(self))

        guard diffToTruncated != .zero else {
            return (self, _encoreIsEven(truncatedCount))
        }

        let ceiled = truncated + (self < .zero ? .zero - increment : increment)
        let diffToCeiled = _encoreAbs(_encoreAbs(ceiled) - _encoreAbs(self))

        let rounded: Duration
        switch rule {
        case .up: rounded = Swift.max(truncated, ceiled)
        case .down: rounded = Swift.min(truncated, ceiled)
        case .towardZero: rounded = truncated
        case .awayFromZero: rounded = ceiled
        case .toNearestOrAwayFromZero:
            rounded = diffToTruncated < diffToCeiled ? truncated : ceiled
        case .toNearestOrEven:
            if diffToTruncated < diffToCeiled || diffToTruncated == diffToCeiled && _encoreIsEven(truncatedCount) {
                rounded = truncated
            } else {
                rounded = ceiled
            }
        @unknown default:
            rounded = truncated
        }
        return (rounded, _encoreIsEven(truncatedCount) == (rounded == truncated))
    }

    /// `count % 2 == .zero` of Apple's code: the count is carried as the Duration's raw value (a multiple of 10^18 is even).
    private func _encoreIsEven(_ count: Duration) -> Bool {
        count.components.attoseconds % 2 == 0
    }

    private func _encoreRoundedTowardZero(toMultipleOf divisor: Duration) -> (duration: Duration, count: Duration) {
        let absSelf = _encoreAbs(self)
        let (s, _) = absSelf.components
        let absDiv = _encoreAbs(divisor)
        let (ds, dattos) = absDiv.components

        let absCount: Duration
        let absValue: Duration

        if absDiv == .zero {
            absCount = .zero
            absValue = absSelf
        } else if ds == 0 {
            absCount = absSelf / dattos
            absValue = absCount * dattos
        } else if dattos == 0 {
            absCount = .init(secondsComponent: 0, attosecondsComponent: s / ds)
            absValue = .init(secondsComponent: ds * (s / ds), attosecondsComponent: 0)
        } else if absSelf < absDiv {
            absCount = .zero
            absValue = .zero
        } else {
            let count = UInt64(absSelf / absDiv)
            let remainder = absSelf - (absDiv * count)
            let remainderCount = Int64(remainder / absDiv)
            absCount = .init(secondsComponent: 0, attosecondsComponent: 1) * count
                     + .init(secondsComponent: 0, attosecondsComponent: 1) * remainderCount
            absValue = absDiv * count + absDiv * remainderCount
        }

        if (self < Self.zero) != (divisor < Self.zero) {
            return (.zero - absValue, .zero - absCount)
        } else {
            return (absValue, absCount)
        }
    }

    /// Duration.bound(for:in:countingDown:roundingRule:) of Duration+Formatting.swift
    fileprivate static func _encoreBound(for input: Duration, in interval: Duration, countingDown: Bool,
                                         roundingRule: FloatingPointRoundingRule) -> (bound: Duration, includedInRangeOfInput: Bool) {
        let (rounded, roundsToEven) = input._encoreRounded(roundingRule, toMultipleOf: interval)

        let shift: Duration
        switch (roundingRule, input >= .zero) {
        case (.toNearestOrAwayFromZero, _), (.toNearestOrEven, _):
            shift = countingDown ? interval / -2 : interval / 2
        case (.up, _):
            shift = countingDown ? .zero - interval : .zero
        case (.down, _):
            shift = countingDown ? .zero : interval
        case (.towardZero, let inputGeqZero):
            let direction: Int
            if rounded == .zero && countingDown == inputGeqZero {
                direction = countingDown ? -1 : 1
            } else if countingDown == inputGeqZero {
                direction = 0
            } else if inputGeqZero {
                direction = 1
            } else {
                direction = -1
            }
            shift = interval * direction
        case (.awayFromZero, _):
            if input == .zero || countingDown != (input >= .zero) {
                shift = .zero
            } else {
                shift = input >= .zero ? .zero - interval : interval
            }
        @unknown default:
            shift = .zero
        }

        let bound = rounded + shift

        let doesBoundRoundToInput: Bool
        switch (roundingRule, input >= .zero) {
        case (.down, _), (.awayFromZero, false):
            doesBoundRoundToInput = countingDown
        case (.up, _), (.awayFromZero, true):
            doesBoundRoundToInput = !countingDown
        case (.toNearestOrAwayFromZero, _):
            doesBoundRoundToInput = countingDown && bound > .zero || !countingDown && bound < .zero
        case (.toNearestOrEven, _):
            doesBoundRoundToInput = roundsToEven
        case (.towardZero, _):
            doesBoundRoundToInput = (bound >= .zero) == countingDown
        @unknown default:
            doesBoundRoundToInput = false
        }

        return (bound, doesBoundRoundToInput || input == bound)
    }

    /// Duration.interval(fractionalSecondsLength:)
    fileprivate static func _encoreInterval(fractionalSecondsLength: Int) -> Duration {
        let intervalMod3: Int64
        switch fractionalSecondsLength % 3 {
        case 0: intervalMod3 = 1
        case 1: intervalMod3 = 100
        default: intervalMod3 = 10
        }
        switch fractionalSecondsLength {
        case ...0: return .seconds(1)
        case ...3: return .milliseconds(intervalMod3)
        case ...6: return .microseconds(intervalMod3)
        case ...9: return .nanoseconds(intervalMod3)
        default:
            var scale = 1.0
            for _ in 0..<fractionalSecondsLength { scale *= 0.1 }
            return .seconds(scale)
        }
    }
}

// MARK: Units

/// Duration.UnitsFormatStyle.Unit._Unit, ordered from the largest to the smallest unit.
private enum _EncoreDurationUnit: Int, CaseIterable, Comparable {
    case weeks, days, hours, minutes, seconds, milliseconds, microseconds, nanoseconds

    /// Comparison by unit duration, like Apple's (`.weeks > .hours`).
    static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue > rhs.rawValue }

    init?(_ unit: Duration.UnitsFormatStyle.Unit) {
        let all: [(Duration.UnitsFormatStyle.Unit, Self)] = [
            (.weeks, .weeks), (.days, .days), (.hours, .hours), (.minutes, .minutes), (.seconds, .seconds),
            (.milliseconds, .milliseconds), (.microseconds, .microseconds), (.nanoseconds, .nanoseconds)]
        guard let match = all.first(where: { $0.0 == unit }) else { return nil }
        self = match.1
    }

    var secondCoefficient: Int64? {
        switch self {
        case .weeks: return 604_800
        case .days: return 86_400
        case .hours: return 3_600
        case .minutes: return 60
        case .seconds: return 1
        default: return nil
        }
    }

    var secondCoefficientDouble: Double {
        if let c = secondCoefficient { return Double(c) }
        var scale = 1.0
        for _ in 0..<(fractionalDigitOffsetToSecond ?? 0) { scale *= 0.1 }
        return scale
    }

    var fractionalDigitOffsetToSecond: Int? {
        switch self {
        case .seconds: return 0
        case .milliseconds: return 3
        case .microseconds: return 6
        case .nanoseconds: return 9
        default: return nil
        }
    }

    var nanosecondCoefficientsForSubsecondUnits: Int64? {
        switch self {
        case .seconds: return 1_000_000_000
        case .milliseconds: return 1_000_000
        case .microseconds: return 1_000
        case .nanoseconds: return 1
        default: return nil
        }
    }

    /// Duration.interval(for:fractionalDigits:roundingIncrement:)
    func interval(fractionalDigits: Int = 0, roundingIncrement: Double? = nil) -> Duration {
        let fractionalLengthBasedIncrement: Duration
        if self >= .seconds {
            fractionalLengthBasedIncrement = Duration._encoreInterval(fractionalSecondsLength: fractionalDigits) * secondCoefficient!
        } else {
            let offset = fractionalDigitOffsetToSecond!
            fractionalLengthBasedIncrement = Duration._encoreInterval(fractionalSecondsLength: offset + Swift.min(fractionalDigits, Int.max - offset))
        }

        if let roundingIncrement {
            let roundingIncrementBasedIncrement: Duration
            if self >= .seconds {
                roundingIncrementBasedIncrement = .seconds(secondCoefficient!) * roundingIncrement
            } else {
                roundingIncrementBasedIncrement = .nanoseconds(nanosecondCoefficientsForSubsecondUnits!) * roundingIncrement
            }
            return Swift.max(fractionalLengthBasedIncrement, roundingIncrementBasedIncrement)
        } else {
            return fractionalLengthBasedIncrement
        }
    }
}

extension Duration.UnitsFormatStyle {
    private func _encoreInterval(for input: Duration, countingDown: Bool, allowedUnits: [_EncoreDurationUnit]) -> (duration: Duration, forceRoundingToFull: Bool) {
        guard let smallestAllowedUnit = allowedUnits.last else {
            return (.seconds(Int64.max), false)
        }

        var remainder = input
        var visibleUnitLimit = self.maximumUnitCount ?? allowedUnits.count
        var smallestInterval: Duration!
        var forceRoundingToFull = false

        let rule = self.fractionalPartDisplay.roundingRule
        let roundsToHalf = rule == .toNearestOrEven || rule == .toNearestOrAwayFromZero

        for unit in allowedUnits {
            guard visibleUnitLimit > 0 else { break }

            let unitInterval = unit.interval()

            let roundedRemainder = input._encoreRounded(
                increment: smallestAllowedUnit.interval(fractionalDigits: self.fractionalPartDisplay.maximumLength,
                                                        roundingIncrement: self.fractionalPartDisplay.roundingIncrement),
                rule: rule)

            guard unit == smallestAllowedUnit || unitInterval < _encoreAbs(roundedRemainder)
                    || unitInterval == _encoreAbs(roundedRemainder) && (remainder < .zero) == countingDown else {
                continue
            }

            var interval: Duration
            if unit == smallestAllowedUnit || visibleUnitLimit == 1 {
                interval = unit.interval(fractionalDigits: self.fractionalPartDisplay.maximumLength,
                                         roundingIncrement: self.fractionalPartDisplay.roundingIncrement)
            } else {
                interval = unit.interval()
            }

            if roundsToHalf && countingDown == (remainder > .zero) && _encoreAbs(remainder) <= unitInterval + interval / 2
                && unit != smallestAllowedUnit && visibleUnitLimit == 1 {
                forceRoundingToFull = true
            } else {
                forceRoundingToFull = false
            }

            let value = roundedRemainder._encoreRounded(increment: interval, rule: .towardZero)
            remainder -= value

            if value != .zero || self.zeroValueUnitsDisplay != .hide {
                visibleUnitLimit -= 1
            }
            smallestInterval = interval
        }

        return (smallestInterval ?? .seconds(1), forceRoundingToFull)
    }

    private func _encoreBound(for input: Duration, countingDown: Bool) -> (bound: Duration, includedInRangeOfInput: Bool) {
        let units = _EncoreDurationUnit.allCases.filter { unit in
            self.allowedUnits.contains { _EncoreDurationUnit($0) == unit }
        }
        let (interval, forceRoundingToFull) = _encoreInterval(for: input, countingDown: countingDown, allowedUnits: units)

        let (unadjustedBound, includedInRangeOfInput) = Duration._encoreBound(
            for: input, in: interval, countingDown: countingDown,
            roundingRule: forceRoundingToFull ? .towardZero : self.fractionalPartDisplay.roundingRule)

        if forceRoundingToFull {
            let smaller = units.filter { $0.interval() < _encoreAbs(unadjustedBound) }
            let (bound, includedInRangeOfInput) = Duration._encoreBound(
                for: unadjustedBound,
                in: _encoreInterval(for: unadjustedBound, countingDown: countingDown, allowedUnits: smaller).duration,
                countingDown: countingDown, roundingRule: self.fractionalPartDisplay.roundingRule)
            return (bound, includedInRangeOfInput)
        } else {
            return (unadjustedBound, includedInRangeOfInput)
        }
    }
}

extension Duration.UnitsFormatStyle : DiscreteFormatStyle {
    public func discreteInput(before input: Duration) -> Duration? {
        let (bound, isIncluded) = self._encoreBound(for: input, countingDown: true)
        return isIncluded ? bound._encoreNextDown : bound
    }

    public func discreteInput(after input: Duration) -> Duration? {
        let (bound, isIncluded) = self._encoreBound(for: input, countingDown: false)
        return isIncluded ? bound._encoreNextUp : bound
    }
}

extension Duration.UnitsFormatStyle.Attributed {
    fileprivate var _encoreInnerStyle: Duration.UnitsFormatStyle {
        get {
            _encoreChild(self, as: Duration.UnitsFormatStyle.self)
                ?? Duration.UnitsFormatStyle(allowedUnits: [.hours, .minutes, .seconds], width: .abbreviated)
        }
        set { self = newValue.attributed }
    }

    public subscript<T>(dynamicMember key: KeyPath<Duration.UnitsFormatStyle, T>) -> T {
        _encoreInnerStyle[keyPath: key]
    }

    public subscript<T>(dynamicMember key: WritableKeyPath<Duration.UnitsFormatStyle, T>) -> T {
        get { _encoreInnerStyle[keyPath: key] }
        set { _encoreInnerStyle[keyPath: key] = newValue }
    }
}

extension Duration.UnitsFormatStyle.Attributed : DiscreteFormatStyle {
    public func discreteInput(before input: Duration) -> Duration? { _encoreInnerStyle.discreteInput(before: input) }
    public func discreteInput(after input: Duration) -> Duration? { _encoreInnerStyle.discreteInput(after: input) }
}

// MARK: Time

private struct _EncoreTimePattern {
    var fractionalSecondsLength = 0
    var rounding: FloatingPointRoundingRule = .toNearestOrEven
    var isHourMinute = false

    /// Pattern.fields is an enum whose cases carry (fractionalSecondsLength, roundFractionalSeconds) / (roundSeconds).
    init(_ pattern: Duration.TimeFormatStyle.Pattern) {
        guard let fields = _encoreChildren(pattern).first(where: { $0.label == "fields" })?.value else { return }
        guard let payload = _encoreChildren(fields).first else { return }
        isHourMinute = payload.label == "hourMinute"
        for element in _encoreChildren(payload.value) {
            if let value = element.value as? Int, element.label == "fractionalSecondsLength" { fractionalSecondsLength = value }
            if let value = element.value as? FloatingPointRoundingRule { rounding = value }
        }
        if let value = payload.value as? FloatingPointRoundingRule { rounding = value }
    }

    var interval: Duration {
        isHourMinute ? .seconds(60) : Duration._encoreInterval(fractionalSecondsLength: fractionalSecondsLength)
    }
}

extension Duration.TimeFormatStyle : DiscreteFormatStyle {
    public func discreteInput(before input: Duration) -> Duration? {
        let info = _EncoreTimePattern(pattern)
        let (bound, isIncluded) = Duration._encoreBound(for: input, in: info.interval, countingDown: true, roundingRule: info.rounding)
        return isIncluded ? bound._encoreNextDown : bound
    }

    public func discreteInput(after input: Duration) -> Duration? {
        let info = _EncoreTimePattern(pattern)
        let (bound, isIncluded) = Duration._encoreBound(for: input, in: info.interval, countingDown: false, roundingRule: info.rounding)
        return isIncluded ? bound._encoreNextUp : bound
    }

    /// See the file header: iOS 16's TimeFormatStyle cannot carry the grouping rule, so the style is returned unchanged.
    public func grouping(_ grouping: NumberFormatStyleConfiguration.Grouping) -> Duration.TimeFormatStyle {
        self
    }

    public var grouping: NumberFormatStyleConfiguration.Grouping {
        get { .automatic }
        set { _ = newValue }
    }
}

extension Duration.TimeFormatStyle.Attributed {
    fileprivate var _encoreInnerStyle: Duration.TimeFormatStyle {
        get {
            let pattern = _encoreChild(self, as: Duration.TimeFormatStyle.Pattern.self) ?? .hourMinuteSecond(padHourToLength: 1)
            let locale = _encoreChild(self, as: Locale.self) ?? .autoupdatingCurrent
            return Duration.TimeFormatStyle(pattern: pattern, locale: locale)
        }
        set { self = newValue.attributed }
    }

    public func grouping(_ grouping: NumberFormatStyleConfiguration.Grouping) -> Duration.TimeFormatStyle.Attributed {
        self
    }

    public subscript<T>(dynamicMember key: KeyPath<Duration.TimeFormatStyle, T>) -> T {
        _encoreInnerStyle[keyPath: key]
    }

    public subscript<T>(dynamicMember key: WritableKeyPath<Duration.TimeFormatStyle, T>) -> T {
        get { _encoreInnerStyle[keyPath: key] }
        set { _encoreInnerStyle[keyPath: key] = newValue }
    }
}

extension Duration.TimeFormatStyle.Attributed : DiscreteFormatStyle {
    public func discreteInput(before input: Duration) -> Duration? { _encoreInnerStyle.discreteInput(before: input) }
    public func discreteInput(after input: Duration) -> Duration? { _encoreInnerStyle.discreteInput(after: input) }
}
