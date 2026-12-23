// Internal stdlib helpers that RangeSet.swift / RangeSetRanges.swift / DiscontiguousSlice.swift (swift-6.4.2)
// use but that the Swift module does not export. All are internal here, so they add no exported symbols.
// Copied or reduced from stdlib/public/core/{CollectionAlgorithms,ArrayShared,AssertCommon}.swift.

extension Collection {
  internal func _partitioningIndex(
    where predicate: (Element) throws -> Bool
  ) rethrows -> Index {
    var n = count
    var l = startIndex
    while n > 0 {
      let half = n / 2
      let mid = index(l, offsetBy: half)
      if try predicate(self[mid]) {
        n = half
      } else {
        l = index(after: mid)
        n -= half + 1
      }
    }
    return l
  }

  internal func _makeCollectionDescription(withTypeName type: String? = nil) -> String {
    var result = ""
    if let type = type { result += "\(type)([" } else { result += "[" }
    var first = true
    for item in self {
      if first { first = false } else { result += ", " }
      debugPrint(item, terminator: "", to: &result)
    }
    result += type != nil ? "])" : "]"
    return result
  }
}

@inline(__always)
internal func _precondition(
  _ condition: @autoclosure () -> Bool, _ message: StaticString = StaticString(),
  file: StaticString = #file, line: UInt = #line
) {
  if !condition() { Swift.fatalError(String(describing: message), file: file, line: line) }
}

@inline(never)
internal func _preconditionFailure(
  _ message: StaticString = StaticString(), file: StaticString = #file, line: UInt = #line
) -> Never {
  Swift.fatalError(String(describing: message), file: file, line: line)
}
