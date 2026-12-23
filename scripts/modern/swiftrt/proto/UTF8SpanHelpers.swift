// Internal helpers that swift-6.4.2's UTF8Span*.swift call but that are `internal` to the stdlib module:
//  * UTF-8 decoding helpers: UnicodeHelpers.swift (verbatim, `_internalInvariant` compiled out as in a release stdlib).
//  * `UnsafeRawPointer` scalar/character helpers: UTF8SpanInternalHelpers.swift, verbatim except for the two grapheme
//    breaking entry points (`_nextCharacterStart`, `_previousCharacterStart`).
//
// Grapheme breaking: Apple's versions run the `_GraphemeBreakingState` machine over the stdlib's Unicode property
// tables (`_swift_stdlib_getGraphemeBreakProperty`, ...), none of which iOS 16's libswiftCore exports. Here the same
// machine is driven through the public `Unicode._CharacterRecognizer` API that iOS 16 does export (it is what
// `String`/`Character` use on the device), so character boundaries are exactly the device's own `Character`
// boundaries (Unicode 14 rules: no GB9c Indic conjunct rule). Forward search is Apple's algorithm
// (`_nextGraphemeClusterBoundary`: fresh state, feed scalars until the first break). Backward search finds a "safe"
// boundary at or before the target with `quickBreak` (a definite break between two scalars regardless of context,
// TR#29 section 6.4) and runs the forward machine from there, instead of Apple's pairwise look-back; results are
// the same, the cost is the distance to the nearest safe point.

import Builtin

@inline(__always)
internal func _internalInvariant(
  _ condition: @autoclosure () -> Bool, _ message: StaticString = StaticString(),
  file: StaticString = #file, line: UInt = #line
) {}

extension Unicode.Scalar {
  @inline(__always)
  internal init(_unchecked value: UInt32) {
    self = unsafeBitCast(value, to: Unicode.Scalar.self)
  }
}

@inline(__always)
internal func _decodeUTF8(_ x: UInt8) -> Unicode.Scalar {
  return Unicode.Scalar(_unchecked: UInt32(x))
}

@inline(__always)
internal func _decodeUTF8(_ x: UInt8, _ y: UInt8) -> Unicode.Scalar {
  let x = UInt32(x)
  let value = ((x & 0b0001_1111) &<< 6) | _continuationPayload(y)
  return Unicode.Scalar(_unchecked: value)
}

@inline(__always)
internal func _decodeUTF8(
  _ x: UInt8, _ y: UInt8, _ z: UInt8
) -> Unicode.Scalar {
  let x = UInt32(x)
  let value = ((x & 0b0000_1111) &<< 12)
            | (_continuationPayload(y) &<< 6)
            | _continuationPayload(z)
  return Unicode.Scalar(_unchecked: value)
}

@inline(__always)
internal func _decodeUTF8(
  _ x: UInt8, _ y: UInt8, _ z: UInt8, _ w: UInt8
) -> Unicode.Scalar {
  let x = UInt32(x)
  let value = ((x & 0b0000_1111) &<< 18)
            | (_continuationPayload(y) &<< 12)
            | (_continuationPayload(z) &<< 6)
            | _continuationPayload(w)
  return Unicode.Scalar(_unchecked: value)
}

@inline(__always)
internal func _utf8ScalarLength(_ x: UInt8) -> Int {
  if UTF8.isASCII(x) { return 1 }
  return (~x).leadingZeroBitCount
}

@inline(__always)
internal func _continuationPayload(_ x: UInt8) -> UInt32 {
  return UInt32(x & 0x3F)
}

extension UnsafeRawPointer {
  internal func _loadByte(_ i: Int) -> UInt8 {
    return unsafe (self+i).loadUnaligned(as: UInt8.self)
  }

  internal func _isUTF8Continuation(_ i: Int) -> Bool {
    unsafe UTF8.isContinuation(_loadByte(i))
  }

  internal func _isScalarAligned(_ i: Int) -> Bool {
    return unsafe !_isUTF8Continuation(i)
  }

  internal func _scalarLength(startingAt i: Int) -> Int {
    unsafe _utf8ScalarLength(_loadByte(i))
  }

  internal func _decodeScalar(
    startingAt i: Int
  ) -> (Unicode.Scalar, nextScalarStart: Int) {
    let cu0 = unsafe _loadByte(i)
    let len = _utf8ScalarLength(cu0)
    let next = len &+ i
    switch  len {
    case 1: return (_decodeUTF8(cu0), next)
    case 2: return unsafe (_decodeUTF8(cu0, _loadByte(i &+ 1)), next)
    case 3: return unsafe (
      _decodeUTF8(cu0, _loadByte(i &+ 1), _loadByte(i &+ 2)), next
    )
    case 4:
      return (
        unsafe _decodeUTF8(
          cu0, _loadByte(i &+ 1), _loadByte(i &+ 2), _loadByte(i &+ 3)
        ),
        next
      )
    default: Builtin.unreachable()
    }
  }

  internal func _decodeScalar(
    endingAt i: Int
  ) -> (Unicode.Scalar, previousScalarStart: Int) {
    let start = unsafe _previousScalarStart(i)
    return unsafe (_decodeScalar(startingAt: start).0, start)
  }

  internal func _previousScalarStart(_ i: Int) -> Int {
    var prev = i &- 1
    while unsafe _isUTF8Continuation(prev) {
      prev &-= 1
    }
    return prev
  }

  internal func _scalarAlign(_ i: Int) -> Int {
    var i = i
    while _slowPath(unsafe !_isScalarAligned(i)) {
      i &-= 1
    }
    return i
  }
}

extension UnsafeRawPointer {
  internal func _urbp(_ range: Range<Int>) -> UnsafeRawBufferPointer {
    unsafe .init(start: self + range.lowerBound, count: range.count)
  }

  internal func _str(_ range: Range<Int>) -> String {
    unsafe String(decoding: _urbp(range) , as: UTF8.self)
  }

  /// Start of the character following the one that starts at `i` (Apple: `_nextGraphemeClusterBoundary`).
  internal func _nextCharacterStart(
    _ i: Int, limitedBy end: Int
  ) -> Int {
    var recognizer = Unicode._CharacterRecognizer()
    var (scalar, pos) = unsafe _decodeScalar(startingAt: i)
    // The first scalar always "breaks" (start of text); the recognizer's state is fresh afterwards.
    _ = recognizer.hasBreak(before: scalar)
    while pos < end {
      let (next, nextPos) = unsafe _decodeScalar(startingAt: pos)
      if recognizer.hasBreak(before: next) { return pos }
      pos = nextPos
    }
    return end
  }

  /// Start of the character that ends at `i` (or that contains the scalar before `i`).
  internal func _previousCharacterStart(
    _ i: Int,
    limitedBy end: Int
  ) -> Int {
    let last = unsafe _previousScalarStart(i)
    // Walk back to a context-free break (or the start of the text).
    var safe = last
    var safeScalar = unsafe _decodeScalar(startingAt: safe).0
    while safe > 0 {
      let p = unsafe _previousScalarStart(safe)
      let (ps, _) = unsafe _decodeScalar(startingAt: p)
      if Unicode._CharacterRecognizer.quickBreak(between: ps, and: safeScalar) == true { break }
      safe = p
      safeScalar = ps
    }
    // Run the forward machine from there up to (and including) the scalar at `last`.
    var recognizer = Unicode._CharacterRecognizer()
    var start = safe
    var pos = safe
    while pos <= last {
      let (scalar, next) = unsafe _decodeScalar(startingAt: pos)
      if recognizer.hasBreak(before: scalar) { start = pos }
      pos = next
    }
    return start
  }

  internal func _decodeCharacter(
    startingAt i: Int, limitedBy end: Int
  ) -> (Character, nextCharacterStart: Int) {
    let nextStart = unsafe _nextCharacterStart(i, limitedBy: end)
    return unsafe (Character(_str(i..<nextStart)), nextStart)
  }

  internal func _decodeCharacter(
    endingAt i: Int,
    limitedBy end: Int
  ) -> (Character, nextCharacterStart: Int) {
    let start = unsafe _previousCharacterStart(i, limitedBy: end)
    return unsafe (Character(_str(start..<i)), start)
  }
}
