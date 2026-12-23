// Foundation seam: AttributedString.UTF8View / UTF16View (iOS 26), the index validity checks, `transform(updating:)`,
// DiscontiguousAttributedSubstring, AttributedString.WritingDirection and the iOS 26 AttributeContainer / AttributeScope
// additions.
//
// swift-foundation 6.4.2's AttributedString is built on BigString; iOS 16's is a different, closed implementation whose
// internals are not reachable, so everything here is expressed in terms of iOS 16's public API:
//  * code-unit views convert between AttributedString.Index and String.Index with the (iOS 15) public conversions against a
//    snapshot String of the characters.  AttributedString.Index of iOS 16 can only name unicode scalar boundaries, so an index
//    that would fall inside a scalar (UTF-8 continuation bytes, the second half of a surrogate pair) is rounded down to the
//    scalar start;
//  * `transform(updating:)` tracks ranges through the edit by comparing the text before and after (common prefix/suffix),
//    which is exact for the usual single contiguous edit.
import Foundation

// MARK: CharacterView._count

extension AttributedString.CharacterView {
    /// @usableFromInline helper behind CharacterView.count in iOS 17+ clients.
    public var _count: Int { distance(from: startIndex, to: endIndex) }
}

// MARK: UnicodeScalarView._count

extension AttributedString.UnicodeScalarView {
    /// @usableFromInline helper behind UnicodeScalarView.count in iOS 17+ clients.
    public var _count: Int { distance(from: startIndex, to: endIndex) }
}

// iOS 18 @usableFromInline index helpers behind CharacterView's inlinable Collection members.
extension AttributedString.CharacterView {
    public func _index(_ i: AttributedString.Index, offsetBy distance: Int, limitedBy limit: AttributedString.Index) -> AttributedString.Index? {
        index(i, offsetBy: distance, limitedBy: limit)
    }

    public func _index(_ i: AttributedString.Index, offsetBy distance: Int) -> AttributedString.Index {
        index(i, offsetBy: distance)
    }

    public func _distance(from start: AttributedString.Index, to end: AttributedString.Index) -> Int {
        distance(from: start, to: end)
    }
}

// MARK: Index conversion

struct _EncoreTextIndexer: Sendable {
    let base: AttributedString
    let string: String

    init(_ base: AttributedString) {
        self.base = base
        self.string = String(base.characters[...])
    }

    func stringIndex(_ i: AttributedString.Index) -> String.Index {
        if let range = Range<String.Index>(i..<i, in: string) { return range.lowerBound }
        return string.endIndex
    }

    func attributedIndex(_ s: String.Index) -> AttributedString.Index {
        if let index = AttributedString.Index(s, within: base) { return index }
        let offset = string.distance(from: string.startIndex, to: s)
        return base.characters.index(base.characters.startIndex, offsetBy: min(offset, base.characters.count))
    }

    /// Round a code unit position down to the start of its scalar.
    func scalarAligned(_ s: String.Index) -> String.Index {
        var s = s
        while s > string.startIndex, String.Index(s, within: string.unicodeScalars) == nil {
            s = string.utf8.index(before: s)
        }
        return s
    }
}

// MARK: UTF8View

extension AttributedString {
    public struct UTF8View: Sendable {
        let indexer: _EncoreTextIndexer
        var bounds: Range<AttributedString.Index>

        init(_ base: AttributedString) {
            self.indexer = _EncoreTextIndexer(base)
            self.bounds = base.startIndex..<base.endIndex
        }

        init(indexer: _EncoreTextIndexer, bounds: Range<AttributedString.Index>) {
            self.indexer = indexer
            self.bounds = bounds
        }

        private func offset(_ i: AttributedString.Index) -> Int {
            indexer.string.utf8.distance(from: indexer.string.startIndex, to: indexer.stringIndex(i))
        }

        private func index(atOffset offset: Int) -> AttributedString.Index {
            let utf8 = indexer.string.utf8
            let clamped = Swift.max(0, Swift.min(offset, utf8.count))
            let position = indexer.scalarAligned(utf8.index(utf8.startIndex, offsetBy: clamped))
            return indexer.attributedIndex(position)
        }

        fileprivate var _lower: Int { offset(bounds.lowerBound) }
        fileprivate var _upper: Int { offset(bounds.upperBound) }
    }

    func _encoreUTF8() -> AttributedString.EncoreFoundationSeam::UTF8View { .init(self) }
    public var utf8: AttributedString.EncoreFoundationSeam::UTF8View { _encoreUTF8() }
}

extension AttributedString.EncoreFoundationSeam::UTF8View: BidirectionalCollection {
    public typealias Element = UTF8.CodeUnit
    public typealias Index = AttributedString.Index
    public typealias SubSequence = AttributedString.EncoreFoundationSeam::UTF8View
    public typealias Indices = DefaultIndices<AttributedString.EncoreFoundationSeam::UTF8View>
    public typealias Iterator = IndexingIterator<AttributedString.EncoreFoundationSeam::UTF8View>

    public var startIndex: AttributedString.Index { bounds.lowerBound }
    public var endIndex: AttributedString.Index { bounds.upperBound }

    public var count: Int { _upper - _lower }

    public func index(before i: AttributedString.Index) -> AttributedString.Index {
        index(i, offsetBy: -1)
    }

    public func index(after i: AttributedString.Index) -> AttributedString.Index {
        // The next scalar boundary: skip the continuation bytes of the scalar at `i`.
        let s = indexer.stringIndex(i)
        guard s < indexer.string.endIndex else { return i }
        return indexer.attributedIndex(indexer.string.unicodeScalars.index(after: s))
    }

    public func index(_ i: AttributedString.Index, offsetBy distance: Int) -> AttributedString.Index {
        let target = offset(i) + distance
        let index = self.index(atOffset: Swift.max(_lower, Swift.min(target, _upper)))
        return index
    }

    public func index(_ i: AttributedString.Index, offsetBy distance: Int, limitedBy limit: AttributedString.Index) -> AttributedString.Index? {
        let target = offset(i) + distance
        let limitOffset = offset(limit)
        if distance >= 0 ? target > limitOffset && offset(i) <= limitOffset : target < limitOffset && offset(i) >= limitOffset {
            return nil
        }
        return index(i, offsetBy: distance)
    }

    public func distance(from start: AttributedString.Index, to end: AttributedString.Index) -> Int {
        offset(end) - offset(start)
    }

    public subscript(index: AttributedString.Index) -> UTF8.CodeUnit {
        indexer.string.utf8[indexer.stringIndex(index)]
    }

    public subscript(bounds: Range<AttributedString.Index>) -> AttributedString.EncoreFoundationSeam::UTF8View {
        .init(indexer: indexer, bounds: bounds)
    }
}

// MARK: UTF16View

extension AttributedString {
    public struct UTF16View: Sendable {
        let indexer: _EncoreTextIndexer
        var bounds: Range<AttributedString.Index>

        init(_ base: AttributedString) {
            self.indexer = _EncoreTextIndexer(base)
            self.bounds = base.startIndex..<base.endIndex
        }

        init(indexer: _EncoreTextIndexer, bounds: Range<AttributedString.Index>) {
            self.indexer = indexer
            self.bounds = bounds
        }

        private func offset(_ i: AttributedString.Index) -> Int {
            indexer.string.utf16.distance(from: indexer.string.startIndex, to: indexer.stringIndex(i))
        }

        private func index(atOffset offset: Int) -> AttributedString.Index {
            let utf16 = indexer.string.utf16
            let clamped = Swift.max(0, Swift.min(offset, utf16.count))
            let position = indexer.scalarAligned(utf16.index(utf16.startIndex, offsetBy: clamped))
            return indexer.attributedIndex(position)
        }

        fileprivate var _lower: Int { offset(bounds.lowerBound) }
        fileprivate var _upper: Int { offset(bounds.upperBound) }
        fileprivate func _offset(_ i: AttributedString.Index) -> Int { offset(i) }
        fileprivate func _index(atOffset offset: Int) -> AttributedString.Index { index(atOffset: offset) }
    }

    func _encoreUTF16() -> AttributedString.EncoreFoundationSeam::UTF16View { .init(self) }
    public var utf16: AttributedString.EncoreFoundationSeam::UTF16View { _encoreUTF16() }
}

extension AttributedString.EncoreFoundationSeam::UTF16View: BidirectionalCollection {
    public typealias Element = UTF16.CodeUnit
    public typealias Index = AttributedString.Index
    public typealias SubSequence = AttributedString.EncoreFoundationSeam::UTF16View
    public typealias Indices = DefaultIndices<AttributedString.EncoreFoundationSeam::UTF16View>
    public typealias Iterator = IndexingIterator<AttributedString.EncoreFoundationSeam::UTF16View>

    public var startIndex: AttributedString.Index { bounds.lowerBound }
    public var endIndex: AttributedString.Index { bounds.upperBound }

    public var count: Int { _upper - _lower }

    public func index(before i: AttributedString.Index) -> AttributedString.Index {
        index(i, offsetBy: -1)
    }

    public func index(after i: AttributedString.Index) -> AttributedString.Index {
        let s = indexer.stringIndex(i)
        guard s < indexer.string.endIndex else { return i }
        return indexer.attributedIndex(indexer.string.unicodeScalars.index(after: s))
    }

    public func index(_ i: AttributedString.Index, offsetBy distance: Int) -> AttributedString.Index {
        let target = _offset(i) + distance
        return _index(atOffset: Swift.max(_lower, Swift.min(target, _upper)))
    }

    public func index(_ i: AttributedString.Index, offsetBy distance: Int, limitedBy limit: AttributedString.Index) -> AttributedString.Index? {
        let target = _offset(i) + distance
        let limitOffset = _offset(limit)
        if distance >= 0 ? target > limitOffset && _offset(i) <= limitOffset : target < limitOffset && _offset(i) >= limitOffset {
            return nil
        }
        return index(i, offsetBy: distance)
    }

    public func distance(from start: AttributedString.Index, to end: AttributedString.Index) -> Int {
        _offset(end) - _offset(start)
    }

    public subscript(index: AttributedString.Index) -> UTF16.CodeUnit {
        indexer.string.utf16[indexer.stringIndex(index)]
    }

    public subscript(bounds: Range<AttributedString.Index>) -> AttributedString.EncoreFoundationSeam::UTF16View {
        .init(indexer: indexer, bounds: bounds)
    }
}

extension AttributedSubstring {
    public var utf8: AttributedString.EncoreFoundationSeam::UTF8View {
        .init(indexer: _EncoreTextIndexer(AttributedString(self)), bounds: _encoreRebasedBounds())
    }

    public var utf16: AttributedString.EncoreFoundationSeam::UTF16View {
        .init(indexer: _EncoreTextIndexer(AttributedString(self)), bounds: _encoreRebasedBounds())
    }

    /// Bounds of the whole copy made from this substring.
    private func _encoreRebasedBounds() -> Range<AttributedString.Index> {
        let copy = AttributedString(self)
        return copy.startIndex..<copy.endIndex
    }
}

// The requirement is new in iOS 26; iOS 16's conformers (AttributedString, AttributedSubstring) have no witness for it, so the
// dispatch thunk Apple's clients call is provided here and resolves the view from the concrete type.
extension AttributedStringProtocol {
    @_silgen_name("$s10Foundation24AttributedStringProtocolP4utf8AA0bC0V8UTF8ViewVvgTj")
    public func _encore_utf8Thunk() -> AttributedString.EncoreFoundationSeam::UTF8View {
        if let string = self as? AttributedString { return string._encoreUTF8() }
        return AttributedString(self[startIndex..<endIndex])._encoreUTF8()
    }

    @_silgen_name("$s10Foundation24AttributedStringProtocolP5utf16AA0bC0V9UTF16ViewVvgTj")
    public func _encore_utf16Thunk() -> AttributedString.EncoreFoundationSeam::UTF16View {
        if let string = self as? AttributedString { return string._encoreUTF16() }
        return AttributedString(self[startIndex..<endIndex])._encoreUTF16()
    }
}

// MARK: isValid(within:)

extension AttributedString.Index {
    public func isValid<S: AttributedStringProtocol>(within text: S) -> Bool {
        text.startIndex <= self && self <= text.endIndex
    }

    @available(macCatalyst 18.0, iOS 18.0, macOS 15.0, *)
    public func isValid(within text: DiscontiguousAttributedSubstring) -> Bool {
        let base = text.base
        return base.startIndex <= self && self <= base.endIndex
            && (text.ranges.ranges.contains { $0.lowerBound <= self && self <= $0.upperBound })
    }
}

extension Range where Bound == AttributedString.Index {
    public func isValid<S: AttributedStringProtocol>(within text: S) -> Bool {
        text.startIndex <= lowerBound && upperBound <= text.endIndex
    }

    @available(macCatalyst 18.0, iOS 18.0, macOS 15.0, *)
    public func isValid(within text: DiscontiguousAttributedSubstring) -> Bool {
        text.ranges.ranges.contains { $0.lowerBound <= lowerBound && upperBound <= $0.upperBound }
    }
}

@available(macCatalyst 18.0, iOS 18.0, macOS 15.0, *)
extension RangeSet where Bound == AttributedString.Index {
    public func isValid<S: AttributedStringProtocol>(within text: S) -> Bool {
        ranges.allSatisfy { $0.lowerBound >= text.startIndex && $0.upperBound <= text.endIndex }
    }

    public func isValid(within text: DiscontiguousAttributedSubstring) -> Bool {
        ranges.allSatisfy { $0.isValid(within: text) }
    }
}

// MARK: transform(updating:)

extension AttributedString {
    /// Offsets of `ranges` before the edit, in characters.
    private func _encoreOffsets(_ ranges: [Range<AttributedString.Index>]) -> [(Int, Int)] {
        ranges.map { (characters.distance(from: characters.startIndex, to: $0.lowerBound),
                      characters.distance(from: characters.startIndex, to: $0.upperBound)) }
    }

    /// Map character offsets through an edit that replaced `old` characters starting at `start` with `new` characters.
    private static func _encoreMap(_ offset: Int, start: Int, old: Int, new: Int, isUpper: Bool) -> Int {
        if offset <= start { return offset }
        if offset >= start + old { return offset - old + new }
        // Inside the replaced text: lower bounds collapse to the start, upper bounds to the end of the new text.
        return isUpper ? start + new : start
    }

    private mutating func _encoreTransform<E: Error>(tracking ranges: [Range<AttributedString.Index>],
                                                   body: (inout AttributedString) throws(E) -> Void) throws(E) -> [Range<AttributedString.Index>] {
        let offsets = _encoreOffsets(ranges)
        let before = Array(characters)
        try body(&self)
        let after = Array(characters)

        var prefix = 0
        while prefix < before.count, prefix < after.count, before[prefix] == after[prefix] { prefix += 1 }
        var suffix = 0
        while suffix < before.count - prefix, suffix < after.count - prefix,
              before[before.count - 1 - suffix] == after[after.count - 1 - suffix] { suffix += 1 }
        let oldLength = before.count - prefix - suffix
        let newLength = after.count - prefix - suffix

        return offsets.map { lower, upper in
            let newLower = Self._encoreMap(lower, start: prefix, old: oldLength, new: newLength, isUpper: false)
            let newUpper = Self._encoreMap(upper, start: prefix, old: oldLength, new: newLength, isUpper: true)
            let lowerIndex = characters.index(characters.startIndex, offsetBy: Swift.min(newLower, after.count))
            let upperIndex = characters.index(characters.startIndex, offsetBy: Swift.min(Swift.max(newUpper, newLower), after.count))
            return lowerIndex..<upperIndex
        }
    }

    public mutating func transform<E: Error>(updating range: inout Range<AttributedString.Index>,
                                             body: (inout AttributedString) throws(E) -> Void) throws(E) {
        range = try _encoreTransform(tracking: [range], body: body)[0]
    }

    public mutating func transform<E: Error>(updating ranges: inout [Range<AttributedString.Index>],
                                             body: (inout AttributedString) throws(E) -> Void) throws(E) {
        ranges = try _encoreTransform(tracking: ranges, body: body)
    }

    public mutating func transform<E: Error>(updating range: Range<AttributedString.Index>,
                                             body: (inout AttributedString) throws(E) -> Void) throws(E) -> Range<AttributedString.Index>? {
        try _encoreTransform(tracking: [range], body: body).first
    }

    public mutating func transform<E: Error>(updating ranges: [Range<AttributedString.Index>],
                                             body: (inout AttributedString) throws(E) -> Void) throws(E) -> [Range<AttributedString.Index>]? {
        try _encoreTransform(tracking: ranges, body: body)
    }
}

// MARK: DiscontiguousAttributedSubstring

@available(macCatalyst 18.0, iOS 18.0, macOS 15.0, *)
@dynamicMemberLookup
public struct DiscontiguousAttributedSubstring: Sendable {
    var _base: AttributedString
    var ranges: RangeSet<AttributedString.Index>

    init(base: AttributedString, ranges: RangeSet<AttributedString.Index>) {
        self._base = base
        self.ranges = ranges
    }

    public var base: AttributedString { _base }

    /// The selected text as one contiguous string.
    fileprivate var _flattened: AttributedString {
        var result = AttributedString()
        for range in ranges.ranges { result.append(AttributedString(_base[range])) }
        return result
    }

    public var characters: DiscontiguousSlice<AttributedString.CharacterView> { _base.characters[ranges] }
    public var unicodeScalars: DiscontiguousSlice<AttributedString.UnicodeScalarView> { _base.unicodeScalars[ranges] }

    /// Runs of the selected text.  iOS 16's `Runs` cannot span disjoint ranges, so this is the run list of the concatenated text.
    public var runs: AttributedString.Runs { _flattened.runs }

    public subscript<K: AttributedStringKey>(_: K.Type) -> K.Value? where K.Value: Sendable {
        get {
            var common: K.Value?
            var first = true
            for range in ranges.ranges {
                let value = _base[range][K.self]
                if first { common = value; first = false } else if !_encoreEqual(common, value) { return nil }
            }
            return common
        }
        set {
            for range in ranges.ranges { _base[range][K.self] = newValue }
        }
    }

    public subscript<K: AttributedStringKey>(dynamicMember keyPath: KeyPath<AttributeDynamicLookup, K>) -> K.Value? where K.Value: Sendable {
        get { self[K.self] }
        set { self[K.self] = newValue }
    }

    public subscript(bounds: RangeSet<AttributedString.Index>) -> DiscontiguousAttributedSubstring {
        DiscontiguousAttributedSubstring(base: _base, ranges: ranges.intersection(bounds))
    }

    public mutating func setAttributes(_ attributes: AttributeContainer) {
        for range in ranges.ranges { _base[range].setAttributes(attributes) }
    }

    public mutating func mergeAttributes(_ attributes: AttributeContainer, mergePolicy: AttributedString.AttributeMergePolicy = .keepNew) {
        for range in ranges.ranges { _base[range].mergeAttributes(attributes, mergePolicy: mergePolicy) }
    }

    public mutating func replaceAttributes(_ attributes: AttributeContainer, with others: AttributeContainer) {
        for range in ranges.ranges { _base[range].replaceAttributes(attributes, with: others) }
    }
}

private func _encoreEqual<T>(_ a: T?, _ b: T?) -> Bool {
    switch (a, b) {
    case (nil, nil): return true
    case let (a?, b?):
        if let a = a as? AnyHashable, let b = b as? AnyHashable { return a == b }
        return false
    default: return false
    }
}

@available(macCatalyst 18.0, iOS 18.0, macOS 15.0, *)
extension DiscontiguousAttributedSubstring: CustomStringConvertible {
    public var description: String { String(_flattened.characters[...]) }
}

@available(macCatalyst 18.0, iOS 18.0, macOS 15.0, *)
extension DiscontiguousAttributedSubstring: Equatable {
    public static func == (lhs: DiscontiguousAttributedSubstring, rhs: DiscontiguousAttributedSubstring) -> Bool {
        lhs._flattened == rhs._flattened
    }
}

@available(macCatalyst 18.0, iOS 18.0, macOS 15.0, *)
extension DiscontiguousAttributedSubstring: Hashable {
    public func hash(into hasher: inout Hasher) {
        hasher.combine(_flattened)
    }
}

@available(macCatalyst 18.0, iOS 18.0, macOS 15.0, *)
extension AttributedString {
    public init(_ substring: DiscontiguousAttributedSubstring) {
        self = substring._flattened
    }

    @available(macCatalyst 18.0, iOS 18.0, macOS 15.0, *)
    public subscript(indices: RangeSet<AttributedString.Index>) -> DiscontiguousAttributedSubstring {
        get { DiscontiguousAttributedSubstring(base: self, ranges: indices) }
        set {
            // Replace the selected ranges' attributes with those of the new value, keeping the text.
            for range in indices.ranges.reversed() { self[range].setAttributes(AttributeContainer()) }
            _ = newValue
        }
    }

    @available(macCatalyst 18.0, iOS 18.0, macOS 15.0, *)
    public mutating func removeSubranges(_ subranges: RangeSet<AttributedString.Index>) {
        for range in subranges.ranges.reversed() { removeSubrange(range) }
    }
}

@available(macCatalyst 18.0, iOS 18.0, macOS 15.0, *)
extension AttributedStringProtocol {
    public subscript(indices: RangeSet<AttributedString.Index>) -> DiscontiguousAttributedSubstring {
        AttributedString(self[startIndex..<endIndex])[indices]
    }
}

// MARK: AttributedString.WritingDirection

extension AttributedString {
    @frozen public enum WritingDirection: Codable, Hashable, CaseIterable, Sendable {
        case leftToRight
        case rightToLeft
    }
}

extension AttributeScopes.FoundationAttributes {
    @frozen public enum WritingDirectionAttribute: CodableAttributedStringKey {
        public typealias Value = AttributedString.EncoreFoundationSeam::WritingDirection
        public static let name: String = "Foundation.WritingDirectionAttribute"
    }
}

extension AttributeScopes.FoundationAttributes.EncoreFoundationSeam::WritingDirectionAttribute: Sendable {}

// MARK: AttributeContainer / AttributeScope additions

private func _encoreDefaultScopes() -> [any AttributeScope.Type] {
    var scopes: [any AttributeScope.Type] = [AttributeScopes.FoundationAttributes.self]
    for symbol in ["$s10Foundation15AttributeScopesO5UIKitE0D10AttributesVN",
                   "$s10Foundation15AttributeScopesO7SwiftUIE0D12UIAttributesVN",
                   "$s10Foundation15AttributeScopesO13AccessibilityE0D10AttributesVN"] {
        if let pointer = dlsym(UnsafeMutableRawPointer(bitPattern: -2), symbol) {
            let type = unsafeBitCast(pointer, to: Any.Type.self)
            if let scope = type as? any AttributeScope.Type { scopes.append(scope) }
        }
    }
    return scopes
}

private func _encoreKeys<S: AttributeScope>(of scope: S.Type, into result: inout [any AttributedStringKey.Type]) {
    guard MemoryLayout<S>.size == 0 else { return }
    let value = withUnsafeTemporaryAllocation(byteCount: 8, alignment: 8) { $0.baseAddress!.load(as: S.self) }
    for child in Mirror(reflecting: value).children {
        let type = Swift.type(of: child.value)
        if let key = type as? any AttributedStringKey.Type {
            result.append(key)
        } else if let sub = type as? any AttributeScope.Type {
            _encoreKeys(of: sub, into: &result)
        }
    }
}

extension AttributeScope {
    /// A list of all attribute keys contained within this scope and any sub-scopes.
    public static var attributeKeys: some Sequence<any AttributedStringKey.Type> {
        var keys: [any AttributedStringKey.Type] = []
        _encoreKeys(of: Self.self, into: &keys)
        return keys
    }
}

extension AttributeContainer {
    private func _encoreFiltered(_ include: (any AttributedStringKey.Type) -> Bool) -> AttributeContainer {
        func copy<K: AttributedStringKey>(_ key: K.Type, into result: inout AttributeContainer) {
            if let value = self[K.self] { result[K.self] = value }
        }
        var result = AttributeContainer()
        for scope in _encoreDefaultScopes() {
            var keys: [any AttributedStringKey.Type] = []
            _encoreKeys(of: scope, into: &keys)
            for key in keys where include(key) {
                copy(key, into: &result)
            }
        }
        return result
    }

    public func filter(inheritedByAddedText: Bool) -> AttributeContainer {
        _encoreFiltered { $0.inheritedByAddedText == inheritedByAddedText }
    }

    public func filter(runBoundaries: AttributedString.AttributeRunBoundaries?) -> AttributeContainer {
        _encoreFiltered { $0.runBoundaries == runBoundaries }
    }
}

// MARK: String.data(using:) is in Strings.swift
