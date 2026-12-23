// Swift 6.2 stdlib members that live on types owned by iOS 16's libswiftCore (String, Unicode._CharacterRecognizer).
// An `extension String { ... }` compiled in this module would mangle with an extension marker (`sE`) because the
// compiler sees a different module than the type's, so the exact names Apple exports are bound with @_silgen_name
// to free functions. The calling convention is identical (static members take only a thin, zero-size metatype as
// `self`; initializers' allocating entry points `...cfC` take their arguments followed by the thin metatype).

// String.init(copying: UTF8Span)  [public, 6.2]
// Apple: `String._uncheckedFromUTF8(buffer, isASCII:)` (no validation, the span is validly encoded by contract).
// Here: String(decoding:as:), which validates; for valid input the result is identical.
@_silgen_name("$sSS7copyingSSs8UTF8SpanV_tcfC")
public func _encore_String_initCopying(_ codeUnits: UTF8Span) -> String {
  return unsafe codeUnits._withUnsafeBufferPointer {
    unsafe String(decoding: $0, as: UTF8.self)
  }
}

// static String._validate<Encoding: Unicode.Encoding>(_: UnsafeBufferPointer<Encoding.CodeUnit>, as: Encoding.Type)
// -> String?   [@usableFromInline internal, 6.0]
// Apple: UTF-8 / ASCII fast paths over the internal validator, then the generic transcoding loop below. This is
// the generic loop (swift-6.4.2 StringCreate.swift) for every encoding: parse with `Encoding.ForwardParser`,
// re-encode each scalar as UTF-8, return nil on the first parse error.
@_silgen_name("$sSS9_validate_2asSSSgSRy8CodeUnitQzG_xmts16_UnicodeEncodingRzlFZ")
public func _encore_String_validate<Encoding: Unicode.Encoding>(
  _ input: UnsafeBufferPointer<Encoding.CodeUnit>,
  as encoding: Encoding.Type
) -> String? {
  var bytes: [UInt8] = []
  bytes.reserveCapacity(input.count)
  var parser = Encoding.ForwardParser()
  var iterator = unsafe input.makeIterator()
  while true {
    switch unsafe parser.parseScalar(from: &iterator) {
    case .valid(let encoded):
      let scalar = Encoding.decode(encoded)
      guard let utf8 = Unicode.UTF8.encode(scalar) else { return nil }
      bytes.append(contentsOf: utf8)
    case .error:
      return nil
    case .emptyInput:
      return String(decoding: bytes, as: UTF8.self)
    }
  }
}

// static Unicode._CharacterRecognizer.== (_:_:)  [public, 5.9]
// Apple: `left._previous == right._previous && left._state == right._state`. The fields are internal to the stdlib and
// the layout differs between libswiftCore 5.8 (the one loaded here) and 6.x (the one the caller was compiled against),
// so compare the value representation of whatever runtime type this is: two scalars and a handful of Bool flags,
// no padding, canonical Bool bytes, hence byte equality is field equality.
@_silgen_name("$ss7UnicodeO20_CharacterRecognizerV2eeoiySbAD_ADtFZ")
public func _encore_CharacterRecognizer_equal(
  _ left: Unicode._CharacterRecognizer, _ right: Unicode._CharacterRecognizer
) -> Bool {
  var l = left
  var r = right
  return unsafe withUnsafeBytes(of: &l) { lb in
    unsafe withUnsafeBytes(of: &r) { rb in
      lb.elementsEqual(rb)
    }
  }
}
