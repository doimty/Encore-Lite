// Host test of the Foundation seam logic (scripts/modern/foundation/host_test.py).  Runs on macOS against the real Foundation.
import Foundation

var failures = 0
func check(_ condition: Bool, _ message: @autoclosure () -> String, line: Int = #line) {
    if !condition { failures += 1; print("FAIL line \(line): \(message())") }
}
func eq<T: Equatable>(_ a: T, _ b: T, line: Int = #line) {
    if a != b { failures += 1; print("FAIL line \(line): \(a) != \(b)") }
}

var cal = Calendar(identifier: .gregorian)
cal.timeZone = TimeZone(identifier: "UTC")!
let base = Date(timeIntervalSince1970: 1_700_000_000.4)   // 2023-11-14 22:13:20.4 UTC
let en = Locale(identifier: "en_US")

// --- Date.FormatStyle.Attributed + discrete conformance
do {
    let style = Date.FormatStyle(date: .omitted, time: .shortened, locale: en, calendar: cal, timeZone: TimeZone(identifier: "UTC")!)
    let attributed = style.attributedStyle
    eq(String(attributed.format(base).characters[...]), style.format(base))
    // minute granularity: the next change is the next full minute
    let next = style.discreteInput(after: base)
    check(next != nil, "date discrete after")
    if let next {
        let components = cal.dateComponents([.second, .nanosecond], from: next)
        check(components.second == 0, "next bound at :00, got \(components)")
        check(next > base && next.timeIntervalSince(base) <= 60, "bound within a minute: \(next.timeIntervalSince(base))")
    }
    let prev = style.discreteInput(before: base)
    check(prev != nil && prev! < base, "date discrete before \(String(describing: prev))")
    // second granularity
    let seconds = Date.FormatStyle(date: .omitted, time: .standard, locale: en, calendar: cal, timeZone: TimeZone(identifier: "UTC")!)
    let nextSecond = seconds.discreteInput(after: base)!
    check(nextSecond.timeIntervalSince(base) <= 1.0001 && nextSecond > base, "seconds bound \(nextSecond.timeIntervalSince(base))")
    // the typed attributed style forwards
    let nextAttr = attributed.discreteInput(after: base)
    eq(nextAttr, next)
}

// --- Symbol.omitted
do {
    let withDay = Date.FormatStyle(locale: en, calendar: cal, timeZone: TimeZone(identifier: "UTC")!).year().month().day()
    let withoutDay = withDay.day(Date.FormatStyle.Symbol.Day.omitted)
    let reference = Date.FormatStyle(locale: en, calendar: cal, timeZone: TimeZone(identifier: "UTC")!).year().month()
    eq(withoutDay.format(base), reference.format(base))
    check(withDay.format(base) != withoutDay.format(base), "omitted removes the day: \(withDay.format(base))")
}

// --- Verbatim
do {
    let verbatim = Date.VerbatimFormatStyle(format: "\(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased)):\(minute: .twoDigits)",
                                            locale: en, timeZone: TimeZone(identifier: "UTC")!, calendar: cal)
    let next = verbatim.attributedStyle.discreteInput(after: base)!
    check(next.timeIntervalSince(base) <= 60.001 && next > base, "verbatim bound \(next.timeIntervalSince(base))")
}

// --- AnchoredRelativeFormatStyle
do {
    var style = Date.AnchoredRelativeFormatStyle(anchor: base.addingTimeInterval(5 * 3600 + 100), presentation: .numeric,
                                                 unitsStyle: .wide, locale: en, calendar: cal)
    eq(style.format(base), "in 5 hours")
    style.presentation = .named
    let named = Date.AnchoredRelativeFormatStyle(anchor: base.addingTimeInterval(86400), presentation: .named, unitsStyle: .wide, locale: en, calendar: cal)
    eq(named.format(base), "tomorrow")
    let anchored = Date.AnchoredRelativeFormatStyle(anchor: base.addingTimeInterval(125), presentation: .numeric, unitsStyle: .wide, locale: en, calendar: cal)
    eq(anchored.format(base), "in 2 minutes")
    let after = anchored.discreteInput(after: base)
    check(after != nil && after! > base, "anchored discrete after")
    if let after { check(anchored.format(after) != anchored.format(base) || anchored.format(after.addingTimeInterval(1)) != anchored.format(base), "output changes by \(after.timeIntervalSince(base))") }
    let encoded = try! JSONEncoder().encode(anchored)
    let decoded = try! JSONDecoder().decode(Date.EncoreFoundationSeam::AnchoredRelativeFormatStyle.self, from: encoded)
    eq(decoded, anchored)
}

// --- ComponentsFormatStyle (isPositive default, discrete)
do {
    let style = Date.ComponentsFormatStyle(style: .wide, locale: en, calendar: cal, fields: [.minute, .second])
    eq(style.isPositive, true)
    let range = base..<base.addingTimeInterval(65.5)
    let next = style.discreteInput(after: range)
    check(next != nil, "components discrete after")
    if let next { check(next.upperBound > range.upperBound && next.upperBound.timeIntervalSince(range.upperBound) <= 1.0001, "step \(next.upperBound.timeIntervalSince(range.upperBound))") }
}

// --- Duration styles
do {
    var units = Duration.UnitsFormatStyle(allowedUnits: [.minutes, .seconds], width: .abbreviated)
    units.locale = en
    let next = units.discreteInput(after: .seconds(75))!
    check(next > .seconds(75) && next <= .seconds(76), "units after 75s -> \(next)")
    eq(units.format(next), units.format(.seconds(76)))
    let before = units.discreteInput(before: .seconds(75))!
    check(before < .seconds(75) && before >= .seconds(74), "units before 75s -> \(before)")
    let time = Duration.TimeFormatStyle(pattern: .minuteSecond(padMinuteToLength: 2), locale: en)
    let nextTime = time.discreteInput(after: .seconds(5.2))!
    check(nextTime > .seconds(5.2) && nextTime <= .seconds(6.5), "time after 5.2s -> \(nextTime)")
    eq(time.attributed.discreteInput(after: .seconds(5.2)), nextTime)
    eq(units.attributed.locale(en), units.attributed)
    check(time.grouping(.never) == time, "grouping is a no-op on iOS 16")
}

// --- AttributedString code unit views
do {
    let text = AttributedString("héllo🎉 world")
    let expected8 = "héllo🎉 world".utf8.count
    let expected16 = "héllo🎉 world".utf16.count
    eq(text.EncoreFoundationSeam::utf8.count, expected8)
    eq(text.EncoreFoundationSeam::utf16.count, expected16)
    let u16 = text.EncoreFoundationSeam::utf16
    let start = u16.startIndex
    let i2 = u16.index(start, offsetBy: 2)
    eq(u16.distance(from: start, to: i2), 2)
    eq(u16[u16.index(start, offsetBy: 1)], UInt16(0xE9))        // é
    let u8 = text.EncoreFoundationSeam::utf8
    eq(u8[u8.startIndex], UInt8(ascii: "h"))
    // 'é' occupies two UTF-8 bytes: offset 1 is its start, offset 3 is the next character
    eq(String(text.characters[text.characters.startIndex..<u8.index(u8.startIndex, offsetBy: 3)]), "hé")
    eq(text.characters._count, 12)
}

// --- isValid / transform(updating:)
do {
    var text = AttributedString("Hello world")
    let range = text.index(text.startIndex, offsetByCharacters: 6)..<text.endIndex      // "world"
    check(range.isValid(within: text), "range valid")
    check(text.startIndex.isValid(within: text), "index valid")
    var tracked = range
    text.transform(updating: &tracked) { $0.insert(AttributedString("big "), at: $0.startIndex) }
    eq(String(text.characters[tracked]), "world")
    eq(String(text.characters[...]), "big Hello world")
    var ranges = [text.startIndex..<text.index(text.startIndex, offsetByCharacters: 3), tracked]
    text.transform(updating: &ranges) { $0.removeSubrange($0.startIndex..<$0.index($0.startIndex, offsetByCharacters: 4)) }
    eq(String(text.characters[ranges[1]]), "world")
    eq(String(text.characters[...]), "Hello world")
}

// --- DiscontiguousAttributedSubstring
if #available(macOS 15, *) {
    let text = AttributedString("abcdefgh")
    var set = RangeSet<AttributedString.Index>()
    set.insert(contentsOf: text.index(text.startIndex, offsetByCharacters: 1)..<text.index(text.startIndex, offsetByCharacters: 3))
    set.insert(contentsOf: text.index(text.startIndex, offsetByCharacters: 5)..<text.endIndex)
    let sub = EncoreFoundationSeam::DiscontiguousAttributedSubstring(base: text, ranges: set)
    eq(sub.description, "bcfgh")
    eq(AttributedString(sub).characters.count, 5)
    check(set.EncoreFoundationSeam::isValid(within: text), "rangeset valid")
}

// --- ProgressManager
if #available(macOS 15, *) {
    let root = ProgressManager(totalCount: 10)
    let childA = root.subprogress(assigningCount: 6).start(totalCount: 4)
    childA.complete(count: 2)
    eq(root.fractionCompleted, 0.3)
    root.complete(count: 4)
    eq(root.fractionCompleted, 0.7)
    childA.complete(count: 2)
    eq(root.fractionCompleted, 1.0)
    check(root.isFinished, "root finished")
    let nsProgress = Progress(totalUnitCount: 10)
    let sub = nsProgress.EncoreFoundationSeam::subprogress(assigningCount: 10)
    let child = sub.start(totalCount: 4)
    child.complete(count: 2)
    eq(nsProgress.fractionCompleted, 0.5)
}

// --- Predicate
if #available(macOS 15, *) {
    typealias PE = PredicateExpressions
    let isFive = Predicate<Int>({ x in PE.build_Equal(lhs: PE.build_Arg(x), rhs: PE.build_Arg(5)) })
    eq(try! isFive.evaluate(5), true)
    eq(try! isFive.evaluate(6), false)
    let either = Predicate<Int>({ x in
        PE.build_Disjunction(lhs: PE.build_Equal(lhs: PE.build_Arg(x), rhs: PE.build_Arg(1)),
                             rhs: PE.build_Equal(lhs: PE.build_Arg(x), rhs: PE.build_Arg(2)))
    })
    eq(try! either.evaluate(2), true)
    eq(try! either.evaluate(3), false)
    let composed = Predicate<Int>({ x in
        PE.build_evaluate(PE.build_Arg(isFive), PE.build_Arg(x))
    })
    eq(try! composed.evaluate(5), true)
    let text = Predicate<String>({ s in PE.build_localizedStandardContains(PE.build_Arg(s), PE.build_Arg("ell")) })
    eq(try! text.evaluate("Hello"), true)
    let numbers = Predicate<NSNumber>({ n in PE.build_Equal(lhs: PE.build_KeyPath(root: PE.build_Arg(n), keyPath: \.intValue), rhs: PE.build_Arg(7)) })
    let ns = NSPredicate(numbers)!
    check(ns.evaluate(with: NSNumber(value: 7)) && !ns.evaluate(with: NSNumber(value: 8)), "block NSPredicate evaluates the swift predicate")
}

// --- scope keys, container filters, writing direction
do {
    let keys = Array(AttributeScopes.FoundationAttributes.attributeKeys)
    check(keys.count > 10, "foundation scope has keys: \(keys.count)")
    var container = AttributeContainer()
    container.link = URL(string: "https://example.com")
    container.inlinePresentationIntent = .emphasized
    let inherited = container.filter(inheritedByAddedText: true)
    let notInherited = container.filter(inheritedByAddedText: false)
    check(inherited.link != nil || notInherited.link != nil, "link partitioned")
    check((inherited.link != nil) != (notInherited.link != nil), "link in exactly one side")
    eq(AttributedString.EncoreFoundationSeam::WritingDirection.allCases.count, 2)
    eq(AttributeScopes.FoundationAttributes.EncoreFoundationSeam::WritingDirectionAttribute.name, "Foundation.WritingDirectionAttribute")
}

// --- coders with configuration
struct ConfiguredItem: EncodableWithConfiguration, DecodableWithConfiguration, Equatable {
    var n: Int
    enum Key: String, CodingKey { case n }
    func encode(to encoder: Encoder, configuration: Int) throws {
        var container = encoder.container(keyedBy: Key.self)
        try container.encode(n + configuration, forKey: .n)
    }
    init(n: Int) { self.n = n }
    init(from decoder: Decoder, configuration: Int) throws {
        n = try decoder.container(keyedBy: Key.self).decode(Int.self, forKey: .n) - configuration
    }
}
do {
    let item = ConfiguredItem(n: 5)
    let data = try! JSONEncoder()._encore_encode(item, configuration: 100)
    eq(String(decoding: data, as: UTF8.self), "{\"n\":105}")
    eq(try! JSONDecoder()._encore_decode(ConfiguredItem.self, from: data, configuration: 100), item)
    let plist = try! PropertyListEncoder()._encore_encode(item, configuration: 7)
    eq(try! PropertyListDecoder()._encore_decode(ConfiguredItem.self, from: plist, configuration: 7), item)
}

if CommandLine.arguments.contains("-v") {
    let style = Date.FormatStyle(date: .omitted, time: .standard, locale: en, calendar: cal, timeZone: TimeZone(identifier: "UTC")!)
    print("seconds style:", style.format(base), "next:", style.discreteInput(after: base)!.timeIntervalSince(base), "prev:", style.discreteInput(before: base)!.timeIntervalSince(base))
    let rel = Date.AnchoredRelativeFormatStyle(anchor: base.addingTimeInterval(125), presentation: .numeric, unitsStyle: .abbreviated, locale: en, calendar: cal)
    print("relative:", rel.format(base), "|", rel.format(base.addingTimeInterval(30)), "next:", rel.discreteInput(after: base)!.timeIntervalSince(base))
    var units = Duration.UnitsFormatStyle(allowedUnits: [.hours, .minutes, .seconds], width: .abbreviated)
    units.locale = en
    print("units:", units.format(.seconds(3725)), "next:", units.discreteInput(after: .seconds(3725))!, "before:", units.discreteInput(before: .seconds(3725))!)
}
print(failures == 0 ? "ALL SEAM HOST TESTS PASSED" : "\(failures) failure(s)")
exit(failures == 0 ? 0 : 1)
