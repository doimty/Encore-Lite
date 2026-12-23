// Standard library entry points that Swift 6 clients import by name.

// ContiguousArray<AnyObject>._reserveCapacityImpl(minimumCapacity:growForAppend:), a pre-specialization iOS 16
// lacks. reserveCapacity leaves the buffer unique and large enough; appends grow geometrically.
extension ContiguousArray where Element == AnyObject {
  @_silgen_name("$ss15ContiguousArrayV20_reserveCapacityImpl07minimumD013growForAppendySi_SbtFyXl_Ts5")
  public mutating func _encoreReserveCapacity(minimumCapacity: Int, growForAppend: Bool) {
    var requested = minimumCapacity
    if growForAppend && minimumCapacity > capacity && capacity < Int.max / 2 {
      requested = Swift.max(minimumCapacity, capacity * 2)
    }
    reserveCapacity(requested)
  }
}

// static String._validate<Encoding>(_: UnsafeBufferPointer<Encoding.CodeUnit>, as: Encoding.Type) -> String?
// The generic transcoding loop of StringCreate.swift (as in scripts/modern/swiftrt/proto/UTF8SpanStdlib.swift):
// nil on the first ill-formed sequence. The static member's thin metatype `self` is not passed.
@_silgen_name("$sSS9_validate_2asSSSgSRy8CodeUnitQzG_xmts16_UnicodeEncodingRzlFZ")
public func _encoreStringValidate<Encoding: Unicode.Encoding>(
  _ input: UnsafeBufferPointer<Encoding.CodeUnit>,
  as encoding: Encoding.Type
) -> String? {
  var bytes: [UInt8] = []
  bytes.reserveCapacity(input.count)
  var parser = Encoding.ForwardParser()
  var iterator = input.makeIterator()
  while true {
    switch parser.parseScalar(from: &iterator) {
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
