// The newer runtime specializes these buffer operations for AnyObject.
// Array and ContiguousArray are frozen, single-buffer wrappers. Consume the
// old value and let iOS 16 perform a native copy-on-write reservation.
private func requestedSize(_ size: Int, count: Int, grow: Bool) -> Int {
    guard grow && count < Int.max / 2 else { return size }
    return max(size, count * 2)
}

extension ContiguousArray where Element == AnyObject {
    @_silgen_name("$ss22_ContiguousArrayBufferV20_consumeAndCreateNew14bufferIsUnique15minimumCapacity13growForAppendAByxGSb_SiSbtFyXl_Ts5")
    public consuming func encoreContiguousBuffer(bufferIsUnique: Bool, minimumCapacity: Int,
                                                growForAppend: Bool) -> Self {
        var result = self
        result.reserveCapacity(requestedSize(minimumCapacity, count: result.count, grow: growForAppend))
        return result
    }
}

extension ContiguousArray where Element == AnyObject {
    @_silgen_name("$ss15ContiguousArrayV16_createNewBuffer14bufferIsUnique15minimumCapacity13growForAppendySb_SiSbtFyXl_Ts5")
    public mutating func encoreContiguousNewBuffer(bufferIsUnique: Bool, minimumCapacity: Int,
                                                  growForAppend: Bool) {
        reserveCapacity(requestedSize(minimumCapacity, count: count, grow: growForAppend))
    }
}

extension Array where Element == AnyObject {
    @_silgen_name("$ss12_ArrayBufferV20_consumeAndCreateNew14bufferIsUnique15minimumCapacity13growForAppendAByxGSb_SiSbtFyXl_Ts5")
    public consuming func encoreArrayBuffer(bufferIsUnique: Bool, minimumCapacity: Int,
                                           growForAppend: Bool) -> Self {
        var result = self
        result.reserveCapacity(requestedSize(minimumCapacity, count: result.count, grow: growForAppend))
        return result
    }
}
