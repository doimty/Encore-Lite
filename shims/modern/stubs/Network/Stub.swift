// Type-checking stand-in for the parts of iOS 16's Network the Network seam calls (never linked). The SDK module
// cannot be used: it already declares NWPathMonitor's iOS 17 AsyncSequence conformance. Compiled with ABI name
// Network and library evolution, so calls bind to libswiftNetwork's exports.
import Dispatch

public struct NWPath {
    var storage: AnyObject
}

public final class NWPathMonitor {
    public var pathUpdateHandler: ((NWPath) -> Void)? { get { fatalError() } set { fatalError() } }
    public func start(queue: DispatchQueue) { fatalError() }
    public func cancel() { fatalError() }
}
