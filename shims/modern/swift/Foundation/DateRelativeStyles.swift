// Foundation seam: Date.AnchoredRelativeFormatStyle (iOS 18) and the iOS 18 additions of Date.ComponentsFormatStyle.
//
// Port of swift-foundation 6.4.2 FoundationInternationalization/Formatting/Date/Date+AnchoredRelativeFormatStyle.swift and
// Date+RelativeFormatStyle.swift.  Apple's code formats the number/unit pair with ICU's relative-date formatter
// (`ureldatefmt`), which is neither exported by iOS 16's libicucore nor reachable through public API; the pair is
// formatted by NSRelativeDateTimeFormatter instead, which sits on the same ICU formatter (units: wide/spellOut -> full/spellOut,
// abbreviated -> short, narrow -> abbreviated).  Everything that decides *which* number and unit are shown, and the
// discretization bounds, is Apple's algorithm.
import Foundation

// MARK: Units

/// Date.ComponentsFormatStyle.Field.Option of swift-foundation (internal there); ordered from smallest to largest.
enum _EncoreFieldUnit: Int, CaseIterable, Comparable {
    case second, minute, hour, day, week, month, year

    static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }

    var component: Calendar.Component {
        switch self {
        case .year: return .year
        case .month: return .month
        case .week: return .weekOfMonth
        case .day: return .day
        case .hour: return .hour
        case .minute: return .minute
        case .second: return .second
        }
    }

    init?(component: Calendar.Component) {
        switch component {
        case .year: self = .year
        case .month: self = .month
        case .weekOfYear, .weekOfMonth: self = .week
        case .day: self = .day
        case .hour: self = .hour
        case .minute: self = .minute
        case .second: self = .second
        default: return nil
        }
    }

    var field: Date.ComponentsFormatStyle.Field {
        switch self {
        case .year: return .year
        case .month: return .month
        case .week: return .week
        case .day: return .day
        case .hour: return .hour
        case .minute: return .minute
        case .second: return .second
        }
    }

    init?(field: Date.ComponentsFormatStyle.Field) {
        guard let unit = Self.allCases.first(where: { $0.field == field }) else { return nil }
        self = unit
    }
}

/// ICURelativeDateFormatter.sortedAllowedComponents
let _encoreSortedAllowedComponents: [Calendar.Component] = [.year, .month, .weekOfMonth, .day, .hour, .minute, .second]

typealias _EncoreComponentAndValue = (component: Calendar.Component, value: Int)

extension DateComponents {
    /// `value(for:)`, with nil for an unset field. Before iOS 17, Foundation returns NSDateComponentUndefined (Int.max).
    func _encoreValue(for component: Calendar.Component) -> Int? {
        guard let value = self.value(for: component), value != Int.max else { return nil }
        return value
    }

    var _encoreNonZeroComponentsAndValue: [_EncoreComponentAndValue] {
        _encoreSortedAllowedComponents.compactMap {
            guard let value = self._encoreValue(for: $0), value != 0 else { return nil }
            return ($0, value)
        }
    }
}

// MARK: Relative engine (Date.RelativeFormatStyle internals, parameterised)

struct _EncoreRelativeEngine {
    var presentation: Date.RelativeFormatStyle.Presentation
    var unitsStyle: Date.RelativeFormatStyle.UnitsStyle
    var capitalizationContext: FormatStyleCapitalizationContext
    var locale: Locale
    var calendar: Calendar
    var allowedFields: Set<Date.ComponentsFormatStyle.Field>

    enum Strategy { case alignedWithComponentBoundary, rounded }

    var componentAdjustmentStrategy: Strategy {
        presentation == .named ? .alignedWithComponentBoundary : .rounded
    }

    var sortedAllowedComponents: [Calendar.Component] {
        _encoreSortedAllowedComponents.filter { component in
            guard let unit = _EncoreFieldUnit(component: component) else { return false }
            return allowedFields.contains(unit.field)
        }
    }

    func format(_ destDate: Date, refDate: Date) -> String {
        guard let (component, value) = largestNonZeroComponent(destDate, reference: refDate, adjustComponent: componentAdjustmentStrategy) else {
            return ""
        }
        return formatted(value: value, component: component)
    }

    private func formatted(value: Int, component: Calendar.Component) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = locale
        formatter.calendar = calendar
        formatter.dateTimeStyle = presentation == .named ? .named : .numeric
        if unitsStyle == .wide {
            formatter.unitsStyle = .full
        } else if unitsStyle == .spellOut {
            formatter.unitsStyle = .spellOut
        } else if unitsStyle == .abbreviated {
            formatter.unitsStyle = .short
        } else {
            formatter.unitsStyle = .abbreviated
        }
        switch capitalizationContext {
        case .standalone: formatter.formattingContext = .standalone
        case .listItem: formatter.formattingContext = .listItem
        case .beginningOfSentence: formatter.formattingContext = .beginningOfSentence
        case .middleOfSentence: formatter.formattingContext = .middleOfSentence
        default: formatter.formattingContext = .unknown
        }
        var components = DateComponents()
        components.setValue(value, for: component)
        return formatter.localizedString(from: components)
    }

    private static func alignedComponentValue(component: Calendar.Component, for destDate: Date, reference refDate: Date, calendar: Calendar, allowedComponents: Set<Calendar.Component>) -> _EncoreComponentAndValue? {
        var refDateStart: Date = refDate
        var interval: TimeInterval = 0
        guard calendar.dateInterval(of: component, start: &refDateStart, interval: &interval, for: refDate) else {
            return nil
        }
        let refDateEnd = refDateStart.addingTimeInterval(interval - 1)
        let dateComponents: DateComponents
        if refDate < destDate {
            dateComponents = calendar.dateComponents(allowedComponents, from: refDateStart, to: destDate)
        } else {
            dateComponents = calendar.dateComponents(allowedComponents, from: refDateEnd, to: destDate)
        }
        return dateComponents._encoreNonZeroComponentsAndValue.first
    }

    private static func roundedLargestComponentValue(refDate: Date, for destDate: Date, calendar: Calendar, allowedComponents: Set<Calendar.Component>, largestAllowedComponent: Calendar.Component) -> _EncoreComponentAndValue? {
        // "day: 1, hour: 11" -> "day: 1"; "day: 1, hour: 15" -> "day: 2"; "hour: 23, minute: 50" -> "hour: 24"
        var components = calendar.dateComponents(Set(_encoreSortedAllowedComponents.filter {
            _EncoreFieldUnit(component: $0)! <= _EncoreFieldUnit(component: largestAllowedComponent)!
        }).union([.nanosecond]), from: refDate, to: destDate)

        if let seconds = components.second, abs(components.nanosecond!) >= 500_000_000 {
            components.second = seconds + components.nanosecond!.signum()
        }

        let largestNonZeroComponent = components._encoreNonZeroComponentsAndValue.first?.component

        // the smallest allowed component that is greater or equal to the largestNonZeroComponent
        let largest = _encoreSortedAllowedComponents.last(where: { component in
            guard allowedComponents.contains(component), let unit = _EncoreFieldUnit(component: component) else { return false }
            guard let largestNonZeroComponent, let largestNonZeroUnit = _EncoreFieldUnit(component: largestNonZeroComponent) else {
                return true
            }
            return unit >= largestNonZeroUnit
        })

        guard let largest else { return nil }

        let secondLargest = _encoreSortedAllowedComponents.first(where: { component in
            _EncoreFieldUnit(component: component)! < _EncoreFieldUnit(component: largest)!
        }).map { component in
            (component: component, value: components._encoreValue(for: component) ?? 0)
        } ?? (.nanosecond, components.nanosecond!)

        var roundedLargest = (component: largest, value: components._encoreValue(for: largest) ?? 0)

        if let range = calendar.range(of: secondLargest.component, in: largest, for: destDate) {
            let v = secondLargest.value
            if abs(v) * 2 >= range.count {
                roundedLargest.value += v > 0 ? 1 : -1
            }
        }

        guard let shiftedDate = calendar.date(byAdding: roundedLargest.component, value: -roundedLargest.value, to: destDate) else {
            return nil
        }

        // re-calculate component in case rounding caused next larger component to become non-zero
        if let newRoundedLargest = calendar.dateComponents(allowedComponents, from: shiftedDate, to: destDate)._encoreNonZeroComponentsAndValue.first,
           newRoundedLargest.component != roundedLargest.component {
            return newRoundedLargest
        } else {
            return roundedLargest
        }
    }

    func largestNonZeroComponent(_ destDate: Date, reference refDate: Date, adjustComponent: Strategy) -> _EncoreComponentAndValue? {
        guard let smallest = self.sortedAllowedComponents.last else { return nil }

        // Precision of `Date` is higher than second, which is the smallest supported unit. Round to seconds.
        let refDate = destDate.addingTimeInterval((refDate.timeIntervalSince(destDate) / 1.0).rounded(.toNearestOrAwayFromZero) * 1.0)

        let allowedComponents = Set(self.sortedAllowedComponents)
        let dateComponents = self.calendar.dateComponents(allowedComponents, from: refDate, to: destDate)

        let compAndValue: _EncoreComponentAndValue
        let largest = dateComponents._encoreNonZeroComponentsAndValue.first ?? (smallest, 0)

        let comp = largest.component
        if comp == .hour || comp == .minute || comp == .second {
            compAndValue = Self.roundedLargestComponentValue(
                refDate: refDate, for: destDate, calendar: calendar,
                allowedComponents: allowedComponents, largestAllowedComponent: comp) ?? largest
        } else {
            compAndValue = Self.alignedComponentValue(
                component: largest.component, for: destDate, reference: refDate, calendar: calendar,
                allowedComponents: allowedComponents) ?? largest
        }
        return compAndValue
    }

    /// `Date.AnchoredRelativeFormatStyle.bound(for:relativeTo:movingDown:countingTowardZero:)`
    func bound(for referenceDate: Date, relativeTo destination: Date, movingDown: Bool, countingTowardZero: Bool) -> (bound: Date, includedInRangeOfInput: Bool)? {
        guard let currentLargest = largestNonZeroComponent(destination, reference: referenceDate, adjustComponent: componentAdjustmentStrategy) else {
            return nil
        }

        let currentLargestField = _EncoreFieldUnit(component: currentLargest.component)!

        let largestField: _EncoreFieldUnit

        if countingTowardZero && abs(currentLargest.value) == 1,
           let nextLargest = usableFields().filter({ $0 < currentLargestField }).first {
            largestField = nextLargest
        } else {
            largestField = currentLargestField
        }

        let alignReferenceDateToBoundsOfLargest = largestField > .hour

        let largest: _EncoreComponentAndValue
        if largestField != currentLargestField,
           let range = calendar.range(of: largestField.component, in: currentLargest.component, for: destination),
           let lastDateRoundedToLargest = calendar.date(byAdding: currentLargest.component, value: movingDown ? 1 : -1, to: destination) {

            let truncatedNextLargestCount = (0...range.count + 1).lazy.reversed().compactMap { count -> Int? in
                guard let date = calendar.date(byAdding: largestField.component, value: -currentLargest.value * count, to: destination) else {
                    return nil
                }
                guard movingDown ? date <= lastDateRoundedToLargest : date >= lastDateRoundedToLargest && date > referenceDate else {
                    return nil
                }
                if count < range.count + 1 && !movingDown && date > lastDateRoundedToLargest {
                    return count + 1
                } else {
                    return count
                }
            }.first ?? range.count

            largest = (largestField.component, currentLargest.value * truncatedNextLargestCount)
        } else {
            largest = currentLargest
        }

        var alignedReferenceDate = calendar.date(byAdding: largest.component, value: -largest.value, to: destination)

        if alignReferenceDateToBoundsOfLargest {
            alignedReferenceDate = alignedReferenceDate?._encoreAligned(to: movingDown ? .start : .end, of: largest.component, in: calendar)
            let nanoseconds = calendar.component(.nanosecond, from: destination)
            if movingDown {
                alignedReferenceDate = alignedReferenceDate?.addingTimeInterval(1e-9 * Double(nanoseconds))
            } else {
                alignedReferenceDate = alignedReferenceDate?.addingTimeInterval(1e-9 * Double(nanoseconds - 1_000_000_000))
            }
        }

        guard var alignedReferenceDate else { return nil }

        let roundingComponents: [Calendar.Component]
        if !alignReferenceDateToBoundsOfLargest,
           let secondLargestComponent = _encoreSortedAllowedComponents.first(where: { component in
               guard let unit = _EncoreFieldUnit(component: component) else { return false }
               return unit < largestField
           }) {
            roundingComponents = [secondLargestComponent, .nanosecond]
        } else {
            roundingComponents = [.nanosecond]
        }

        let movingDirection = movingDown ? -1 : 1

        for roundingComponent in roundingComponents {
            let roundingDirection: Int
            if roundingComponent == .nanosecond && roundingComponents.count > 1 {
                roundingDirection = countingTowardZero == movingDown ? -1 : 1
            } else {
                roundingDirection = movingDirection
            }

            guard let coefficient = calendar.range(of: roundingComponent, in: largest.component, for: destination)?.count,
                  let realignedReferenceDate = calendar.date(byAdding: roundingComponent, value: roundingDirection * coefficient / 2, to: alignedReferenceDate) else {
                return (alignedReferenceDate, true)
            }
            alignedReferenceDate = realignedReferenceDate
        }

        let includedInRangeOfInput = countingTowardZero && ((referenceDate < destination) == (alignedReferenceDate < destination))
        return (alignedReferenceDate, includedInRangeOfInput)
    }

    private func usableFields() -> [_EncoreFieldUnit] {
        allowedFields.compactMap { _EncoreFieldUnit(field: $0) }.sorted(by: >)
    }
}

extension Date {
    fileprivate enum _EncoreBound { case start, end }

    fileprivate func _encoreAligned(to bound: _EncoreBound, of component: Calendar.Component, in calendar: Calendar) -> Date? {
        var refDateStart: Date = self
        var interval: TimeInterval = 0
        guard calendar.dateInterval(of: component, start: &refDateStart, interval: &interval, for: self) else { return nil }
        switch bound {
        case .start: return refDateStart
        case .end: return refDateStart.addingTimeInterval(interval.nextDown)
        }
    }
}

// MARK: Date.AnchoredRelativeFormatStyle

extension Date {
    /// A relative format style that is detached from the system time, and instead formats an anchor date relative to the
    /// format input.
    public struct AnchoredRelativeFormatStyle : Codable, Hashable, Sendable {
        public typealias Presentation = Date.RelativeFormatStyle.Presentation
        public typealias UnitsStyle = Date.RelativeFormatStyle.UnitsStyle
        public typealias Field = Date.ComponentsFormatStyle.Field

        /// The date the formatted output refers to from the perspective of the input values.
        public var anchor: Date
        public var presentation: Presentation
        public var unitsStyle: UnitsStyle
        public var capitalizationContext: FormatStyleCapitalizationContext
        public var locale: Locale
        public var calendar: Calendar
        /// The fields that can be used in the formatted output.
        public var allowedFields: Set<Field>

        private enum CodingKeys: String, CodingKey {
            case anchor, presentation, unitsStyle, capitalizationContext, locale, calendar, allowedFields
        }

        static var _encoreAllFields: Set<Field> { Set(_EncoreFieldUnit.allCases.map(\.field)) }

        public init(anchor: Date, presentation: Presentation = .numeric, unitsStyle: UnitsStyle = .wide, locale: Locale = .autoupdatingCurrent, calendar: Calendar = .autoupdatingCurrent, capitalizationContext: FormatStyleCapitalizationContext = .unknown) {
            self.anchor = anchor
            self.presentation = presentation
            self.unitsStyle = unitsStyle
            self.capitalizationContext = capitalizationContext
            self.locale = locale
            self.calendar = calendar
            self.allowedFields = Self._encoreAllFields
        }

        public init(anchor: Date, allowedFields: Set<Field>, presentation: Presentation = .numeric, unitsStyle: UnitsStyle = .wide, locale: Locale = .autoupdatingCurrent, calendar: Calendar = .autoupdatingCurrent, capitalizationContext: FormatStyleCapitalizationContext = .unknown) {
            self.anchor = anchor
            self.presentation = presentation
            self.unitsStyle = unitsStyle
            self.capitalizationContext = capitalizationContext
            self.locale = locale
            self.calendar = calendar
            self.allowedFields = allowedFields
        }

        var _engine: _EncoreRelativeEngine {
            .init(presentation: presentation, unitsStyle: unitsStyle, capitalizationContext: capitalizationContext,
                  locale: locale, calendar: calendar, allowedFields: allowedFields)
        }

        public func format(_ input: Date) -> String {
            _engine.format(anchor, refDate: input)
        }

        public func locale(_ locale: Locale) -> Self {
            var copy = self
            copy.locale = locale
            return copy
        }
    }
}

extension Date.EncoreFoundationSeam::AnchoredRelativeFormatStyle : FormatStyle {}

extension Date.EncoreFoundationSeam::AnchoredRelativeFormatStyle : DiscreteFormatStyle {
    public func discreteInput(before input: Date) -> Date? {
        guard let (bound, isIncluded) = _engine.bound(for: input, relativeTo: anchor, movingDown: true, countingTowardZero: input > anchor) else {
            return nil
        }
        return isIncluded ? bound._encoreNextDown : bound
    }

    public func discreteInput(after input: Date) -> Date? {
        guard let (bound, isIncluded) = _engine.bound(for: input, relativeTo: anchor, movingDown: false, countingTowardZero: input < anchor) else {
            return nil
        }
        return isIncluded ? bound._encoreNextUp : bound
    }

    private func _conversionLoss(_ input: Date) -> TimeInterval {
        abs(input.timeIntervalSince(input._encoreNextDown)) + abs(input.timeIntervalSince(Date(_encoreUdate: input._encoreUdate.nextDown)))
            + abs(anchor.timeIntervalSince(anchor._encoreNextDown)) + abs(anchor.timeIntervalSince(Date(_encoreUdate: anchor._encoreUdate.nextDown)))
    }

    public func input(before input: Date) -> Date? {
        let result = input - 2 * _conversionLoss(input)
        return result < input ? result : nil
    }

    public func input(after input: Date) -> Date? {
        let result = input + 2 * _conversionLoss(input)
        return result > input ? result : nil
    }
}

// MARK: Date.ComponentsFormatStyle (iOS 18)

extension Date.ComponentsFormatStyle {
    /// iOS 18 added a stored `isPositive` (default true) that selects which end of the formatted range is the moving one.
    /// iOS 16's struct has no room for it; the property reads as true (the default) and the setter is accepted and ignored.
    public var isPositive: Bool {
        get { true }
        set { _ = newValue }
    }
}

extension Date.ComponentsFormatStyle : DiscreteFormatStyle {
    /// Smallest unit shown by the style (positional by default: seconds).
    private var _encoreSmallestUnit: _EncoreFieldUnit {
        guard let fields = fields, !fields.isEmpty else { return .second }
        return fields.compactMap { _EncoreFieldUnit(field: $0) }.min() ?? .second
    }

    /// First value strictly after `upper` at which the interval `lower..<upper` crosses into the next multiple of the smallest
    /// unit shown.
    private func _encoreNextUpper(lower: Date, upper: Date) -> Date? {
        let unit = _encoreSmallestUnit
        switch unit {
        case .second, .minute, .hour:
            let step: TimeInterval = unit == .second ? 1 : (unit == .minute ? 60 : 3600)
            let duration = upper.timeIntervalSince(lower)
            let next = lower.addingTimeInterval(((duration / step).rounded(.down) + 1) * step)
            return next > upper ? next : lower.addingTimeInterval(((duration / step).rounded(.down) + 2) * step)
        case .day, .week, .month, .year:
            let component = unit.component
            let count = calendar.dateComponents([component], from: lower, to: upper)._encoreValue(for: component) ?? 0
            return calendar.date(byAdding: component, value: count + 1, to: lower)
        }
    }

    public func discreteInput(before input: Range<Date>) -> Range<Date>? {
        // Positive orientation: the upper bound moves.  Going back in time, the previous change happens when the interval
        // last crossed a multiple of the smallest unit.
        let unit = _encoreSmallestUnit
        let previous: Date?
        switch unit {
        case .second, .minute, .hour:
            let step: TimeInterval = unit == .second ? 1 : (unit == .minute ? 60 : 3600)
            let duration = input.upperBound.timeIntervalSince(input.lowerBound)
            var steps = (duration / step).rounded(.down)
            if steps * step == duration { steps -= 1 }
            previous = input.lowerBound.addingTimeInterval(steps * step)
        case .day, .week, .month, .year:
            let component = unit.component
            let count = calendar.dateComponents([component], from: input.lowerBound, to: input.upperBound)._encoreValue(for: component) ?? 0
            previous = calendar.date(byAdding: component, value: count, to: input.lowerBound)
        }
        guard var bound = previous else { return nil }
        if bound == input.upperBound { bound = bound._encoreNextDown }
        return bound >= input.lowerBound ? input.lowerBound..<bound : nil
    }

    public func discreteInput(after input: Range<Date>) -> Range<Date>? {
        guard var bound = _encoreNextUpper(lower: input.lowerBound, upper: input.upperBound) else { return nil }
        if bound == input.upperBound { bound = bound._encoreNextUp }
        return input.lowerBound <= bound ? input.lowerBound..<bound : nil
    }

    public func input(before input: Range<Date>) -> Range<Date>? {
        let result = Calendar._encoreNextAccuracyStep(for: input.upperBound, direction: .backward)
        return result < input.upperBound && input.lowerBound <= result ? input.lowerBound..<result : nil
    }

    public func input(after input: Range<Date>) -> Range<Date>? {
        let result = Calendar._encoreNextAccuracyStep(for: input.upperBound, direction: .forward)
        return result > input.upperBound ? input.lowerBound..<result : nil
    }
}
