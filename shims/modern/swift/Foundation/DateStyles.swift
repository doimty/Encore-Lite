// Foundation seam: Date.FormatStyle / Date.VerbatimFormatStyle additions of iOS 18
// (`Attributed` typed variants, `attributedStyle`, `Symbol.*.omitted`, DiscreteFormatStyle conformances).
//
// Port of swift-foundation 6.4.2 (FoundationInternationalization/Formatting/Date/DateFormatStyle.swift,
// Date+VerbatimFormatStyle.swift, ICUDateFormatter.swift) on top of iOS 16's public API.  The pieces of Apple's code that read
// internal state (`DateFieldCollection`, the ICU pattern, `ICUDateFormatter`) are replaced by equivalents:
//  * Attributed.format forwards to iOS 16's `attributed` style, which produces the same DateFieldAttribute runs;
//  * the update schedule (which calendar components appear in the output) is derived by formatting a probe date
//    with the attributed style and collecting the `dateField` runs.
//
// New nested types are referenced as `EncoreFoundationSeam::Attributed` wherever the SDK's own (iOS 27) declaration would make
// the name ambiguous.
import Foundation

// MARK: Update schedule

enum _EncoreUpdateSchedule {
    /// Update every `10^magnitude` nanoseconds starting from zero.
    case nanoseconds(magnitude: Int)
    /// Update at the bounds of all components in the set.
    case components(Set<Calendar.Component>)

    init() { self = .components([]) }

    mutating func reduce(with other: Self) {
        switch (self, other) {
        case let (.nanoseconds(magnitude: a), .nanoseconds(magnitude: b)):
            self = .nanoseconds(magnitude: min(a, b))
        case (.nanoseconds, _):
            break
        case (_, .nanoseconds):
            self = other
        case let (.components(a), .components(b)):
            let combination = a.union(b)
            guard !combination.contains(.nanosecond) else {
                self = .nanoseconds(magnitude: 0)
                return
            }
            if combination.contains(.second) {
                self = .components([.second])
                return
            }
            var result = Set<Calendar.Component>()
            if combination.contains(.era) { result.insert(.era) }
            // Everything from minute to day should have aligned bounds.
            for component in [Calendar.Component.minute, .hour, .weekday, .day] where combination.contains(component) {
                result.insert(component)
                self = .components(result)
                return
            }
            // Bounds might not be aligned for the following components.
            result.formUnion(combination.intersection([.weekOfMonth, .weekOfYear, .month, .quarter, .year, .yearForWeekOfYear]))
            self = .components(result)
        }
    }

    var updateIntervals: [(component: Calendar.Component, multitude: Int)] {
        switch self {
        case let .nanoseconds(magnitude: magnitude):
            var value = 1.0
            for _ in 0..<max(0, magnitude) { value *= 10 }
            return [(.nanosecond, Int(value.nextUp))]
        case let .components(components):
            return components.map { ($0, 1) }
        }
    }

    /// Schedule of a formatted output, from the date fields its attributed variant carries.
    static func from(attributed: (Date) -> AttributedString) -> _EncoreUpdateSchedule {
        let probe = Date(timeIntervalSince1970: 1_700_000_000.123456789)
        let output = attributed(probe)
        var schedule = _EncoreUpdateSchedule()
        var fractionDigits: Int?
        for run in output.runs {
            guard let field = run.dateField else { continue }
            switch field {
            case .era: schedule.reduce(with: .components([.era]))
            case .year, .relatedGregorianYear: schedule.reduce(with: .components([.year]))
            case .quarter: schedule.reduce(with: .components([.quarter]))
            case .month: schedule.reduce(with: .components([.month]))
            case .weekOfYear: schedule.reduce(with: .components([.weekOfYear]))
            case .weekOfMonth: schedule.reduce(with: .components([.weekOfMonth]))
            case .weekday, .weekdayOrdinal: schedule.reduce(with: .components([.weekday]))
            case .day: schedule.reduce(with: .components([.day]))
            case .dayOfYear: schedule.reduce(with: .components([.day]))   // Calendar.Component.dayOfYear is iOS 18
            case .amPM, .hour: schedule.reduce(with: .components([.hour]))
            case .minute: schedule.reduce(with: .components([.minute]))
            case .second: schedule.reduce(with: .components([.second]))
            case .timeZone: schedule.reduce(with: .components([.timeZone]))
            case .secondFraction:
                fractionDigits = max(fractionDigits ?? 0, output[run.range].characters.count)
            @unknown default: break
            }
        }
        if let digits = fractionDigits {
            schedule.reduce(with: .nanoseconds(magnitude: max(0, 9 - digits)))
        }
        return schedule
    }
}

extension Calendar.Component {
    var _encoreNextHigherUnit: Calendar.Component? {
        switch self {
        case .timeZone, .calendar, .era: return nil
        case .year, .yearForWeekOfYear: return .era
        case .weekOfYear: return .yearForWeekOfYear
        case .quarter, .month: return .year
        case .day, .weekOfMonth, .weekdayOrdinal: return .month
        case .weekday: return .weekOfMonth
        case .hour: return .day
        case .minute: return .hour
        case .second: return .minute
        case .nanosecond: return .second
        @unknown default: return nil
        }
    }
}

extension Calendar {
    /// Gives an approximation for how inaccurate `date` might be in either `direction` if it was produced
    /// by `bound(for:isLower:updateSchedule)`.
    static func _encoreNextAccuracyStep(for date: Date, direction: Calendar.SearchDirection) -> Date {
        let conversionLoss = abs(date.timeIntervalSince(date._encoreNextDown))
            + abs(date.timeIntervalSince(Date(_encoreUdate: date._encoreUdate.nextDown)))
        let inaccuracy = 9 * conversionLoss
        return direction == .backward ? date - inaccuracy : date + inaccuracy
    }

    func _encoreBound(for input: Date, isLower: Bool, updateSchedule: _EncoreUpdateSchedule) -> (bound: Date, includedInRangeOfInput: Bool)? {
        let zeroDate = self.date(from: .init()) ?? Date(timeIntervalSince1970: 0)
        let towardZero = isLower ? input > zeroDate : input < zeroDate
        var bound: Date?
        for (component, multitude) in updateSchedule.updateIntervals {
            if let next = self._encoreAdvance(input, isLower ? .backward : .forward, by: multitude, component) {
                if let prev = bound {
                    bound = isLower ? max(next, prev) : min(next, prev)
                } else {
                    bound = next
                }
            }
        }
        guard let bound else { return nil }
        return (bound, bound == input || towardZero)
    }

    private func _encoreAdvance(_ date: Date, _ direction: Calendar.SearchDirection, by value: Int, _ component: Component) -> Date? {
        guard component != .nanosecond else {
            // Mimic the floating point rounding of the ICU calendar used by the formatter.
            let udate = date._encoreUdate
            let increment = 1e-6 * Double(value)
            let floored = min((udate / increment).rounded(.down) * increment, udate)
            switch direction {
            case .forward: return max(Date(_encoreUdate: floored + increment), date)
            case .backward: return min(Date(_encoreUdate: floored), date)
            @unknown default: return nil
            }
        }
        guard component != .era else {
            guard let era = self.dateComponents([.era], from: date).era else { return nil }
            return self.nextDate(after: date, matching: .init(era: direction == .backward ? era - value : era + value),
                                 matchingPolicy: .nextTime, direction: direction)
        }
        if direction == .backward {
            guard let shiftedDate = self.date(byAdding: component, value: -value, to: date) else { return nil }
            var dateComponents = DateComponents()
            dateComponents.setValue(self.dateComponents([component], from: date).value(for: component), for: component)
            return self.nextDate(after: shiftedDate, matching: dateComponents, matchingPolicy: .nextTime)
        } else {
            let currentValue = self.component(component, from: date)
            let additiveValue = currentValue + value
            let targetValue: Int
            if let higherComponent = component._encoreNextHigherUnit,
               let validRange = self.range(of: component, in: higherComponent, for: date), !validRange.isEmpty {
                if additiveValue >= validRange.upperBound {
                    targetValue = validRange.lowerBound + (additiveValue % validRange.upperBound)
                } else {
                    targetValue = additiveValue
                }
            } else {
                targetValue = additiveValue
            }
            var components = DateComponents()
            components.setValue(targetValue, for: component)
            return self.nextDate(after: date, matching: components, matchingPolicy: .nextTime)
        }
    }
}

private func _encoreDiscreteBefore(calendar: Calendar, timeZone: TimeZone, schedule: _EncoreUpdateSchedule, input: Date) -> Date? {
    var calendar = calendar
    calendar.timeZone = timeZone
    guard let (bound, isIncluded) = calendar._encoreBound(for: input, isLower: true, updateSchedule: schedule) else { return nil }
    return isIncluded ? bound._encoreNextDown : bound
}

private func _encoreDiscreteAfter(calendar: Calendar, timeZone: TimeZone, schedule: _EncoreUpdateSchedule, input: Date) -> Date? {
    var calendar = calendar
    calendar.timeZone = timeZone
    guard let (bound, isIncluded) = calendar._encoreBound(for: input, isLower: false, updateSchedule: schedule) else { return nil }
    return isIncluded ? bound._encoreNextUp : bound
}

private func _encoreInputBefore(_ input: Date) -> Date? {
    let result = Calendar._encoreNextAccuracyStep(for: input, direction: .backward)
    return result < input ? result : nil
}

private func _encoreInputAfter(_ input: Date) -> Date? {
    let result = Calendar._encoreNextAccuracyStep(for: input, direction: .forward)
    return result > input ? result : nil
}

// MARK: Date.FormatStyle

extension Date.FormatStyle {
    @dynamicMemberLookup
    public struct Attributed : FormatStyle, Sendable {
        var base: Date.FormatStyle

        public subscript<T>(dynamicMember key: KeyPath<Date.FormatStyle, T>) -> T {
            base[keyPath: key]
        }

        public subscript<T>(dynamicMember key: WritableKeyPath<Date.FormatStyle, T>) -> T {
            get { base[keyPath: key] }
            set { base[keyPath: key] = newValue }
        }

        init(style: Date.FormatStyle) {
            self.base = style
        }

        public func format(_ value: Date) -> AttributedString {
            base.attributed.format(value)
        }

        public func locale(_ locale: Locale) -> Self {
            var new = self
            new.base = base.locale(locale)
            return new
        }
    }

    public var attributedStyle: Date.FormatStyle.EncoreFoundationSeam::Attributed {
        .init(style: self)
    }
}

extension Date.FormatStyle.EncoreFoundationSeam::Attributed {
    public func era(_ format: Date.FormatStyle.Symbol.Era = .abbreviated) -> Self {
        var new = self; new.base = base.era(format); return new
    }
    public func year(_ format: Date.FormatStyle.Symbol.Year = .defaultDigits) -> Self {
        var new = self; new.base = base.year(format); return new
    }
    public func quarter(_ format: Date.FormatStyle.Symbol.Quarter = .abbreviated) -> Self {
        var new = self; new.base = base.quarter(format); return new
    }
    public func month(_ format: Date.FormatStyle.Symbol.Month = .abbreviated) -> Self {
        var new = self; new.base = base.month(format); return new
    }
    public func week(_ format: Date.FormatStyle.Symbol.Week = .defaultDigits) -> Self {
        var new = self; new.base = base.week(format); return new
    }
    public func day(_ format: Date.FormatStyle.Symbol.Day = .defaultDigits) -> Self {
        var new = self; new.base = base.day(format); return new
    }
    public func dayOfYear(_ format: Date.FormatStyle.Symbol.DayOfYear = .defaultDigits) -> Self {
        var new = self; new.base = base.dayOfYear(format); return new
    }
    public func weekday(_ format: Date.FormatStyle.Symbol.Weekday = .abbreviated) -> Self {
        var new = self; new.base = base.weekday(format); return new
    }
    public func hour(_ format: Date.FormatStyle.Symbol.Hour = .defaultDigits(amPM: .abbreviated)) -> Self {
        var new = self; new.base = base.hour(format); return new
    }
    public func minute(_ format: Date.FormatStyle.Symbol.Minute = .defaultDigits) -> Self {
        var new = self; new.base = base.minute(format); return new
    }
    public func second(_ format: Date.FormatStyle.Symbol.Second = .defaultDigits) -> Self {
        var new = self; new.base = base.second(format); return new
    }
    public func secondFraction(_ format: Date.FormatStyle.Symbol.SecondFraction) -> Self {
        var new = self; new.base = base.secondFraction(format); return new
    }
    public func timeZone(_ format: Date.FormatStyle.Symbol.TimeZone = .specificName(.short)) -> Self {
        var new = self; new.base = base.timeZone(format); return new
    }
}

extension Date.FormatStyle : DiscreteFormatStyle {
    var _encoreSchedule: _EncoreUpdateSchedule { .from(attributed: { self.attributed.format($0) }) }

    public func discreteInput(before input: Date) -> Date? {
        _encoreDiscreteBefore(calendar: calendar, timeZone: timeZone, schedule: _encoreSchedule, input: input)
    }

    public func discreteInput(after input: Date) -> Date? {
        _encoreDiscreteAfter(calendar: calendar, timeZone: timeZone, schedule: _encoreSchedule, input: input)
    }

    public func input(before input: Date) -> Date? { _encoreInputBefore(input) }
    public func input(after input: Date) -> Date? { _encoreInputAfter(input) }
}

extension Date.FormatStyle.EncoreFoundationSeam::Attributed : DiscreteFormatStyle {
    public func discreteInput(before input: Date) -> Date? { base.discreteInput(before: input) }
    public func discreteInput(after input: Date) -> Date? { base.discreteInput(after: input) }
    public func input(before input: Date) -> Date? { base.input(before: input) }
    public func input(after input: Date) -> Date? { base.input(after: input) }
}

// MARK: Date.VerbatimFormatStyle

extension Date.VerbatimFormatStyle {
    @dynamicMemberLookup
    public struct Attributed : FormatStyle, Sendable {
        var base: Date.VerbatimFormatStyle

        public subscript<T>(dynamicMember key: KeyPath<Date.VerbatimFormatStyle, T>) -> T {
            base[keyPath: key]
        }

        public subscript<T>(dynamicMember key: WritableKeyPath<Date.VerbatimFormatStyle, T>) -> T {
            get { base[keyPath: key] }
            set { base[keyPath: key] = newValue }
        }

        init(style: Date.VerbatimFormatStyle) {
            self.base = style
        }

        public func format(_ value: Date) -> AttributedString {
            base.attributed.format(value)
        }

        public func locale(_ locale: Locale) -> Self {
            var new = self
            new.base = base.locale(locale)
            return new
        }
    }

    public var attributedStyle: Date.VerbatimFormatStyle.EncoreFoundationSeam::Attributed {
        .init(style: self)
    }
}

extension Date.VerbatimFormatStyle : DiscreteFormatStyle {
    var _encoreSchedule: _EncoreUpdateSchedule { .from(attributed: { self.attributed.format($0) }) }

    public func discreteInput(before input: Date) -> Date? {
        _encoreDiscreteBefore(calendar: calendar, timeZone: timeZone, schedule: _encoreSchedule, input: input)
    }

    public func discreteInput(after input: Date) -> Date? {
        _encoreDiscreteAfter(calendar: calendar, timeZone: timeZone, schedule: _encoreSchedule, input: input)
    }

    public func input(before input: Date) -> Date? { _encoreInputBefore(input) }
    public func input(after input: Date) -> Date? { _encoreInputAfter(input) }
}

extension Date.VerbatimFormatStyle.EncoreFoundationSeam::Attributed : DiscreteFormatStyle {
    public func discreteInput(before input: Date) -> Date? { base.discreteInput(before: input) }
    public func discreteInput(after input: Date) -> Date? { base.discreteInput(after: input) }
    public func input(before input: Date) -> Date? { base.input(before: input) }
    public func input(after input: Date) -> Date? { base.input(after: input) }
}

// MARK: Symbol.*.omitted

/// iOS 18 added `omitted` to every field symbol: a symbol whose internal `option` is nil.  iOS 16's symbols have no public
/// way to express that, so the value is built from the Optional's own none representation (each symbol is a struct whose only
/// stored property is `option: <Option>?`).
private protocol _EncoreOptionalNone {
    static func _encoreNoneBytes() -> [UInt8]
}

extension Optional: _EncoreOptionalNone {
    static func _encoreNoneBytes() -> [UInt8] {
        var none: Wrapped? = nil
        return withUnsafeBytes(of: &none) { Array($0) }
    }
}

private func _encoreOmitted<Symbol>(like prototype: Symbol) -> Symbol {
    let size = MemoryLayout<Symbol>.size
    var bytes = [UInt8](repeating: 0, count: size)
    let children = Array(Mirror(reflecting: prototype).children)
    if children.count == 1, let optional = type(of: children[0].value) as? _EncoreOptionalNone.Type {
        let none = optional._encoreNoneBytes()
        if none.count == size { bytes = none }
    }
    return bytes.withUnsafeBytes { $0.loadUnaligned(as: Symbol.self) }
}

extension Date.FormatStyle.Symbol.Era {
    public static let omitted: Self = _encoreOmitted(like: Self.abbreviated)
}
extension Date.FormatStyle.Symbol.Year {
    public static let omitted: Self = _encoreOmitted(like: Self.defaultDigits)
}
extension Date.FormatStyle.Symbol.YearForWeekOfYear {
    public static let omitted: Self = _encoreOmitted(like: Self.defaultDigits)
}
extension Date.FormatStyle.Symbol.CyclicYear {
    public static let omitted: Self = _encoreOmitted(like: Self.abbreviated)
}
extension Date.FormatStyle.Symbol.Quarter {
    public static let omitted: Self = _encoreOmitted(like: Self.abbreviated)
}
extension Date.FormatStyle.Symbol.Month {
    public static let omitted: Self = _encoreOmitted(like: Self.abbreviated)
}
extension Date.FormatStyle.Symbol.Week {
    public static let omitted: Self = _encoreOmitted(like: Self.defaultDigits)
}
extension Date.FormatStyle.Symbol.Day {
    public static let omitted: Self = _encoreOmitted(like: Self.defaultDigits)
}
extension Date.FormatStyle.Symbol.DayOfYear {
    public static let omitted: Self = _encoreOmitted(like: Self.defaultDigits)
}
extension Date.FormatStyle.Symbol.Weekday {
    public static let omitted: Self = _encoreOmitted(like: Self.abbreviated)
}
extension Date.FormatStyle.Symbol.DayPeriod {
    public static let omitted: Self = _encoreOmitted(like: Self.standard(.abbreviated))
}
extension Date.FormatStyle.Symbol.Hour {
    public static let omitted: Self = _encoreOmitted(like: Self.defaultDigits(amPM: .abbreviated))
}
extension Date.FormatStyle.Symbol.Minute {
    public static let omitted: Self = _encoreOmitted(like: Self.defaultDigits)
}
extension Date.FormatStyle.Symbol.Second {
    public static let omitted: Self = _encoreOmitted(like: Self.defaultDigits)
}
extension Date.FormatStyle.Symbol.SecondFraction {
    public static let omitted: Self = _encoreOmitted(like: Self.fractional(1))
}
extension Date.FormatStyle.Symbol.TimeZone {
    public static let omitted: Self = _encoreOmitted(like: Self.specificName(.short))
}
