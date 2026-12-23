// Swift's stored-property KeyPath ABI, for the 64-bit iOS 16 Swift runtime.
// Only construct new read-only key paths. The runtime owns their lifetime.
import ObjectiveC

@_silgen_name("encoreNewStoredPath")
private func newStoredPath(_ type: AnyKeyPath.Type, _ offset: UInt32, _ isClass: Bool) -> UnsafeRawPointer

@_silgen_name("$ss25_createOffsetBasedKeyPath4root5value6offsets03AnydE0CypXp_ypXpSitF")
public func encoreStoredPath(root: Any.Type, value: Any.Type, offset: Int) -> AnyKeyPath {
    precondition(offset >= 0 && offset <= 0x007ffffc, "Unsupported stored-property offset")
    func specializeRoot<Root>(_ type: Root.Type) -> AnyKeyPath {
        func specializeValue<Value>(_ element: Value.Type) -> AnyKeyPath {
            let isClass = Root.self is AnyClass
            let bytes = isClass ? class_getInstanceSize(Root.self as? AnyClass) : MemoryLayout<Root>.size
            // Observation can tag empty marker types with distinct offsets.
            precondition(MemoryLayout<Value>.size == 0 || offset + MemoryLayout<Value>.size <= bytes)
            let storage = newStoredPath(KeyPath<Root, Value>.self, UInt32(offset), isClass)
            return Unmanaged<AnyKeyPath>.fromOpaque(storage).takeRetainedValue()
        }
        return _openExistential(value, do: specializeValue)
    }
    return _openExistential(root, do: specializeRoot)
}
