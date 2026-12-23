// Default implementations that Swift 6.0 added to the Codable container protocols for Int128/UInt128
// (stdlib/public/core/Codable.swift). iOS 16 has no Int128, so nothing can legitimately reach these;
// they exist so dyld can bind the conformance descriptors of ported code and they trap if ever called.
@inline(never)
@usableFromInline
internal func _int128Unsupported() -> Never { fatalError("Int128 coding is not available on this OS") }

extension SingleValueDecodingContainer {
  public func decode(_ type: Int128.Type) throws -> Int128 { _int128Unsupported() }
  public func decode(_ type: UInt128.Type) throws -> UInt128 { _int128Unsupported() }
}
extension SingleValueEncodingContainer {
  public mutating func encode(_ value: Int128) throws { _int128Unsupported() }
  public mutating func encode(_ value: UInt128) throws { _int128Unsupported() }
}
extension UnkeyedDecodingContainer {
  public mutating func decode(_ type: Int128.Type) throws -> Int128 { _int128Unsupported() }
  public mutating func decode(_ type: UInt128.Type) throws -> UInt128 { _int128Unsupported() }
}
extension UnkeyedEncodingContainer {
  public mutating func encode(_ value: Int128) throws { _int128Unsupported() }
  public mutating func encode(_ value: UInt128) throws { _int128Unsupported() }
}

// Keyed containers, decodeIfPresent/encodeIfPresent and encode(contentsOf:) variants.
extension KeyedDecodingContainerProtocol {
  public func decode(_ type: Int128.Type, forKey key: Key) throws -> Int128 { _int128Unsupported() }
  public func decode(_ type: UInt128.Type, forKey key: Key) throws -> UInt128 { _int128Unsupported() }
  public func decodeIfPresent(_ type: Int128.Type, forKey key: Key) throws -> Int128? { _int128Unsupported() }
  public func decodeIfPresent(_ type: UInt128.Type, forKey key: Key) throws -> UInt128? { _int128Unsupported() }
}
extension KeyedEncodingContainerProtocol {
  public mutating func encode(_ value: Int128, forKey key: Key) throws { _int128Unsupported() }
  public mutating func encode(_ value: UInt128, forKey key: Key) throws { _int128Unsupported() }
  public mutating func encodeIfPresent(_ value: Int128?, forKey key: Key) throws { _int128Unsupported() }
  public mutating func encodeIfPresent(_ value: UInt128?, forKey key: Key) throws { _int128Unsupported() }
}
extension UnkeyedDecodingContainer {
  public mutating func decodeIfPresent(_ type: Int128.Type) throws -> Int128? { _int128Unsupported() }
  public mutating func decodeIfPresent(_ type: UInt128.Type) throws -> UInt128? { _int128Unsupported() }
}
extension UnkeyedEncodingContainer {
  public mutating func encode<T: Sequence>(contentsOf sequence: T) throws where T.Element == Int128 { _int128Unsupported() }
  public mutating func encode<T: Sequence>(contentsOf sequence: T) throws where T.Element == UInt128 { _int128Unsupported() }
}
