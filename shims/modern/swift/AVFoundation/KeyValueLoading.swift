// Overlay gaps (docs/modern/overlay-gaps.md): AVAsynchronousKeyValueLoading.value(of:) (iOS 26 ABI of the AVAsyncProperty API).
//
// Compiled as EncoreAVFoundationSeam with ABI name `AVFoundation`. In AVFoundation 27 `value(of:)` is the
// @usableFromInline helper behind the back-deployed `load(_:)`: it returns the value of an already loaded property.
// It is expressed with iOS 16's public `status(of:)` (iOS 15), with an error instead of a trap for properties that are
// not loaded yet.
import Foundation
import AVFoundation

@available(iOS 15.0, macCatalyst 15.0, *)
extension AVAsynchronousKeyValueLoading {
    public func value<T>(of loadedProperty: AVAsyncProperty<Self, T>) throws -> T {
        switch status(of: loadedProperty) {
        case .loaded(let value):
            return value
        case .failed(let error):
            throw error
        default:
            throw NSError(domain: AVFoundationErrorDomain, code: AVError.Code.unknown.rawValue,
                          userInfo: [NSLocalizedDescriptionKey: "AVAsyncProperty value requested before it was loaded"])
        }
    }
}
