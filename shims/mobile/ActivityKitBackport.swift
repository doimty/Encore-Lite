// ActivityKit members added in iOS 17-18 that iOS 18 apps call unconditionally.
// Push-to-start Live Activities need iOS 17.2: there is no token, and the
// token sequence ends immediately. Activity styles need iOS 18; requests use
// the standard style (ActivityKitRequest.s).
//
// ActivityKit is unavailable to the Mac Catalyst SDK this module builds with,
// so these are ABI-equivalent free functions: static members of the generic
// Activity<A> class receive the class metatype in x20, which they ignore.
import Foundation

public enum EncoreActivityStyle: Hashable, Sendable {
    case standard
    case transient
}

@_silgen_name("$s11ActivityKit0A0C16pushToStartToken10Foundation4DataVSgvgZ")
public func _encorePushToStartToken() -> Data? { nil }

// Activity<A>.PushTokenUpdates is a resilient struct whose only stored value
// is an AnyPublisher<Data, Never> (one box reference); its iterator sinks that
// publisher. ActivityKitRequest.s writes a retained box of an already
// completed publisher into the caller's result buffer.
import Combine

private let encoreFinishedTokenPublisher = Empty<Data, Never>().eraseToAnyPublisher()

@_cdecl("encore_finished_token_publisher_box")
public func encoreFinishedTokenPublisherBox() -> UnsafeMutableRawPointer {
    precondition(MemoryLayout<AnyPublisher<Data, Never>>.size == MemoryLayout<UnsafeRawPointer>.size)
    let box = unsafeBitCast(encoreFinishedTokenPublisher, to: UnsafeMutableRawPointer.self)
    _ = Unmanaged<AnyObject>.fromOpaque(box).retain()
    return box
}
