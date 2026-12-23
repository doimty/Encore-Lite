// Declaration-only copy of Swift 6.2's InlineArray (stdlib/public/core/InlineArray.swift). Compiling just the
// declaration with -module-abi-name Swift makes the compiler emit Apple's exact nominal type descriptor
// ($ss11InlineArrayVMn) and metadata accessor ($ss11InlineArrayVMa); its value-generic layout is then
// built at run time through swift_getFixedArrayTypeMetadata (runtime.c).
import Builtin

@frozen
@safe
@_addressableForDependencies
public struct InlineArray<let count: Int, Element: ~Copyable>: ~Copyable {
  @usableFromInline
  internal var _storage: Builtin.FixedArray<count, Element>
}

extension InlineArray: Copyable where Element: Copyable {}
extension InlineArray: BitwiseCopyable where Element: BitwiseCopyable {}
