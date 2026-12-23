// Foundation seam: DiscreteFormatStyle (iOS 18).  Declaration and default implementations are Apple's
// (swift-foundation 6.4.2, FoundationEssentials/Formatting/DiscreteFormatStyle.swift), minus documentation.
//
// The protocol is declared here, in module Foundation (ABI name), so its descriptor `$s10Foundation19DiscreteFormatStyleMp`,
// requirement descriptors (`Tq`), dispatch thunks (`Tj`), base-conformance descriptor (`Tb`) and the constrained default
// implementations come out under Apple's names.  Conformances of iOS 16's own styles are in DateStyles.swift,
// DateRelativeStyles.swift and DurationStyles.swift.
import Foundation

public protocol DiscreteFormatStyle<FormatInput, FormatOutput> : FormatStyle {
    func discreteInput(before input: FormatInput) -> FormatInput?
    func discreteInput(after input: FormatInput) -> FormatInput?
    func input(before input: FormatInput) -> FormatInput?
    func input(after input: FormatInput) -> FormatInput?
}

extension DiscreteFormatStyle where FormatInput : FloatingPoint {
    public func input(before input: FormatInput) -> FormatInput? {
        guard input > -FormatInput.infinity else { return nil }
        return input.nextDown
    }

    public func input(after input: FormatInput) -> FormatInput? {
        guard input < FormatInput.infinity else { return nil }
        return input.nextUp
    }
}

extension DiscreteFormatStyle where FormatInput : FixedWidthInteger {
    public func input(before input: FormatInput) -> FormatInput? {
        guard input > FormatInput.min else { return nil }
        return input - 1
    }

    public func input(after input: FormatInput) -> FormatInput? {
        guard input < FormatInput.max else { return nil }
        return input + 1
    }
}

extension DiscreteFormatStyle where FormatInput == Date {
    public func input(before input: FormatInput) -> FormatInput? {
        guard input > Date.distantPast else { return nil }
        return input._encoreNextDown
    }

    public func input(after input: FormatInput) -> FormatInput? {
        guard input < Date.distantFuture else { return nil }
        return input._encoreNextUp
    }
}

extension Date {
    var _encoreNextDown: Date { .init(timeIntervalSinceReferenceDate: timeIntervalSinceReferenceDate.nextDown) }
    var _encoreNextUp: Date { .init(timeIntervalSinceReferenceDate: timeIntervalSinceReferenceDate.nextUp) }

    /// ICU's UDate: milliseconds since 1970.
    var _encoreUdate: Double { (timeIntervalSinceReferenceDate + 978_307_200) * 1000 }
    init(_encoreUdate udate: Double) { self.init(timeIntervalSinceReferenceDate: udate / 1000 - 978_307_200) }
}

extension DiscreteFormatStyle where FormatInput == Duration {
    public func input(before input: FormatInput) -> FormatInput? {
        guard input > .seconds(Int64.min) else { return nil }
        return input._encoreNextDown
    }

    public func input(after input: FormatInput) -> FormatInput? {
        guard input < .seconds(Int64.max) else { return nil }
        return input._encoreNextUp
    }
}

extension Duration {
    var _encoreNextDown: Duration { self - .init(secondsComponent: 0, attosecondsComponent: 1) }
    var _encoreNextUp: Duration { self + .init(secondsComponent: 0, attosecondsComponent: 1) }
}
