// Swift 6.2 `UTF8Span` core for iOS 16 (libswiftCore 5.8 has no UTF8Span, Span or OutputSpan), compiled with
// -module-abi-name Swift so that the nominal types and their members get Apple's exact mangled names
// ($ss8UTF8SpanV..., $ss8UTF8SpanV17CharacterIteratorV..., $ss10OutputSpanVMa).
//
// What is Apple's and what is not:
//   * UTF8Span's stored layout (raw pointer + UInt64 count/flags: b63 ASCII, b62 NFC, b55:0 count), its initializers,
//     `span`, `count`, `isKnownASCII`/`isKnownNFC` are from swift-6.4.2 stdlib/public/core/UTF8Span.swift and
//     UTF8SpanBits.swift. The iterators (UnicodeScalarIterator, CharacterIterator) and the scalar/character
//     helpers on UTF8Span are Apple's UTF8SpanIterators.swift / UTF8SpanFundamentals.swift compiled unmodified
//     (see build_proto.py); the UnsafeRawPointer helpers they call are in UTF8SpanHelpers.swift.
//   * `Optional._unsafelyUnwrappedUnchecked` is internal; the public `unsafelyUnwrapped` is the same operation in -O.
//   * `Span`'s `_pointer` / `_count` are `@usableFromInline internal`; code outside the stdlib cannot touch them, so
//     they are read through Span's public API (`withUnsafeBufferPointer`) and Span is rebuilt with
//     `Span(_unsafeStart:count:)`. Same representation, same result.
//   * Not included (not imported by anything that has been relinked, and they need stdlib-internal normalization
//     and validation code): init(validating:), checkForASCII/checkForNFC, comparisons, String.utf8Span.
import Builtin

@frozen
@safe
public struct UTF8Span: Copyable, ~Escapable, BitwiseCopyable {
  @usableFromInline
  internal var _unsafeBaseAddress: UnsafeRawPointer?

  /*
   A bit-packed count and flags (such as isASCII)

   ╔═══════╦═════╦══════════╦═══════╗
   ║  b63  ║ b62 ║ b61:56   ║ b55:0 ║
   ╠═══════╬═════╬══════════╬═══════╣
   ║ ASCII ║ NFC ║ reserved ║ count ║
   ╚═══════╩═════╩══════════╩═══════╝
   */
  @usableFromInline
  internal var _countAndFlags: UInt64

  @inline(__always)
  @lifetime(borrow start)
  internal init(
    _unsafeAssumingValidUTF8 start: borrowing UnsafeRawPointer,
    _countAndFlags: UInt64
  ) {
    unsafe self._unsafeBaseAddress = copy start
    self._countAndFlags = _countAndFlags
  }

  /// Creates a UTF8Span, bypassing safety and security checks. The caller
  /// must guarantee that `codeUnits` contains validly-encoded UTF-8, or else
  /// undefined behavior may result upon use. If `isKnownASCII: true is
  /// passed`, the contents must be ASCII, or else undefined behavior may
  /// result upon use.
  @unsafe
  @lifetime(copy codeUnits)
  public init(
    unchecked codeUnits: Span<UInt8>,
    isKnownASCII: Bool = false
  ) {
    self.init(
      _uncheckedAssumingValidUTF8: codeUnits,
      isKnownASCII: isKnownASCII,
      isKnownNFC: false
    )
  }

  @_alwaysEmitIntoClient
  internal func _start() -> UnsafeRawPointer {
    unsafe _unsafeBaseAddress.unsafelyUnwrapped
  }
}

extension UTF8Span {
  @lifetime(copy codeUnits)
  internal init(
    _uncheckedAssumingValidUTF8 codeUnits: consuming Span<UInt8>,
    isKnownASCII: Bool,
    isKnownNFC: Bool
  ) {
    // Apple: `guard let ptr = codeUnits._pointer`, `codeUnits.count` (internal to Span).
    let (base, count) = unsafe codeUnits.withUnsafeBufferPointer {
      unsafe (UnsafeRawPointer($0.baseAddress), $0.count)
    }
    guard let ptr = unsafe base else {
      unsafe self._unsafeBaseAddress = nil
      self._countAndFlags = 0
      return
    }

    unsafe self._unsafeBaseAddress = ptr
    self._countAndFlags = UInt64(truncatingIfNeeded: count)
    if isKnownASCII {
      _setIsASCII()
    }
    if isKnownNFC {
      _setIsNFC()
    }
  }

  /// Calls a closure with a pointer to the viewed contiguous storage.
  @_alwaysEmitIntoClient
  borrowing public func _withUnsafeBufferPointer<
    E: Error, Result: ~Copyable
  >(
    _ body: (_ buffer: UnsafeBufferPointer<UInt8>) throws(E) -> Result
  ) throws(E) -> Result {
    try unsafe body(_start()._ubp(0..<count))
  }

  /// A Boolean value that indicates whether the UTF-8 span is empty.
  public var isEmpty: Bool {
    self.count == 0
  }

  /// A span used to access the code units.
  public var span: Span<UInt8> {
    @lifetime(copy self)
    get {
      // Apple: Span<UInt8>(_unchecked: _unsafeBaseAddress, count: self.count)
      let newSpan: Span<UInt8>
      if let base = unsafe _unsafeBaseAddress {
        newSpan = unsafe Span<UInt8>(
          _unsafeStart: base.assumingMemoryBound(to: UInt8.self), count: self.count)
      } else {
        newSpan = Span<UInt8>()
      }
      return unsafe _overrideLifetime(newSpan, copying: self)
    }
  }

  // UTF8SpanBits.swift
  @_alwaysEmitIntoClient
  public var isKnownASCII: Bool {
    0 != _countAndFlags & Self._asciiBit
  }

  @_alwaysEmitIntoClient
  public var isKnownNFC: Bool {
    0 != _countAndFlags & Self._nfcBit
  }

  @_alwaysEmitIntoClient
  @lifetime(self: copy self)
  internal mutating func _setIsASCII() {
    self._countAndFlags |= Self._asciiBit | Self._nfcBit
  }

  @_alwaysEmitIntoClient
  @lifetime(self: copy self)
  internal mutating func _setIsNFC() {
    self._countAndFlags |= Self._nfcBit
  }

  @_alwaysEmitIntoClient @inline(__always)
  internal static var _asciiBit: UInt64 {
    0x8000_0000_0000_0000
  }

  @_alwaysEmitIntoClient @inline(__always)
  internal static var _nfcBit: UInt64 {
    0x4000_0000_0000_0000
  }

  @_alwaysEmitIntoClient @inline(__always)
  internal static var _countMask: UInt64 {
    0x00FF_FFFF_FFFF_FFFF
  }

  @_alwaysEmitIntoClient @inline(__always)
  internal static var _flagsMask: UInt64 {
    0xFF00_0000_0000_0000
  }

  /// The number of UTF-8 code units in the span.
  @_alwaysEmitIntoClient
  public var count: Int {
    Int(truncatingIfNeeded: _countAndFlags & Self._countMask)
  }
}

extension UnsafeRawPointer {
  @_alwaysEmitIntoClient
  internal func _ubp(_ range: Range<Int>) -> UnsafeBufferPointer<UInt8> {
    unsafe UnsafeBufferPointer<UInt8>(
      start: UnsafePointer((self+range.lowerBound)._rawValue),
      count: range.count)
  }
}

// Declaration-only copy of Swift 6.2's OutputSpan (stdlib/public/core/Span/OutputSpan.swift), same recipe as
// InlineArrayDecl.swift: compiling the declaration under the ABI name Swift makes the compiler emit Apple's
// nominal type descriptor ($ss10OutputSpanVMn) and metadata accessor ($ss10OutputSpanVMa) with its generic
// metadata pattern; its stored layout (pointer, capacity, count) and `deinit` are Apple's.
@safe
@frozen
public struct OutputSpan<Element: ~Copyable>: ~Copyable, ~Escapable {
  @usableFromInline
  internal let _pointer: UnsafeMutableRawPointer?

  public let capacity: Int

  @usableFromInline
  internal var _count: Int

  @_alwaysEmitIntoClient
  @inlinable
  deinit {
    if _count > 0 {
      unsafe _start().withMemoryRebound(
        to: Element.self, capacity: _count
      ) {
        [ workaround = _count ] in
        _ = unsafe $0.deinitialize(count: workaround)
      }
    }
  }

  @_alwaysEmitIntoClient
  @lifetime(immortal)
  public init() {
    unsafe _pointer = nil
    capacity = 0
    _count = 0
  }
}

extension OutputSpan: @unchecked Sendable where Element: Sendable & ~Copyable {}

extension OutputSpan where Element: ~Copyable {
  @_alwaysEmitIntoClient
  @_transparent
  @unsafe
  internal func _start() -> UnsafeMutableRawPointer {
    unsafe _pointer.unsafelyUnwrapped
  }
}
