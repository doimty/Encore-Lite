// vDSP.standardDeviation(_:) for Double (iOS 18): the population standard deviation, via vDSP_normalizeD
// without an output vector. Empty input gives 0.
import Accelerate

extension vDSP {
  @_silgen_name("$s10Accelerate4vDSPO17standardDeviationySdxAA0A13MutableBufferRzSd7ElementRtzlFZ")
  public static func _encoreStandardDeviation<V: AccelerateMutableBuffer>(_ vector: V) -> Double
  where V.Element == Double {
    vector.withUnsafeBufferPointer { buffer in
      guard let base = buffer.baseAddress, !buffer.isEmpty else { return 0 }
      var mean = 0.0, deviation = 0.0
      vDSP_normalizeD(base, 1, nil, 1, &mean, &deviation, vDSP_Length(buffer.count))
      return deviation
    }
  }
}
