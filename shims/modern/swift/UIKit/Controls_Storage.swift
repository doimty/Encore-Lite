// Controls slice: shared helper for properties iOS 16 UIKit has no storage for (iOS 17+ additions that only
// need to read back what was set). Values live in an associated object on the receiver.
import Foundation

final class ControlsStoredValue<T> {
    var value: T
    init(_ value: T) { self.value = value }
}

func controlsStoredValue<T>(_ object: AnyObject, _ key: UnsafeRawPointer) -> T? {
    (objc_getAssociatedObject(object, key) as? ControlsStoredValue<T>)?.value
}

func controlsSetStoredValue<T>(_ object: AnyObject, _ key: UnsafeRawPointer, _ value: T?) {
    objc_setAssociatedObject(object, key, value.map { ControlsStoredValue($0) }, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
}

/// One stable address per call site, used as an association key.
func controlsKey() -> UnsafeRawPointer {
    UnsafeRawPointer(UnsafeMutableRawPointer.allocate(byteCount: 1, alignment: 1))
}
