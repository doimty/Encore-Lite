// NWPathMonitor's iOS 17 AsyncSequence conformance. The SDK's Network declares it already, so this builds against
// shims/modern/stubs/Network (module ABI name Network), as shims/modern/swift/Network does for the other path.
import Dispatch
import NetworkStub

extension NWPathMonitor: AsyncSequence {
    public typealias Element = NWPath

    public struct Iterator: AsyncIteratorProtocol {
        var base: AsyncStream<NWPath>.Iterator
        public mutating func next() async -> NWPath? { await base.next() }
    }

    public func makeAsyncIterator() -> Iterator {
        let paths = AsyncStream<NWPath> { continuation in
            self.pathUpdateHandler = { path in continuation.yield(path) }
            continuation.onTermination = { _ in self.cancel() }
            self.start(queue: DispatchQueue(label: "encore.network.path-monitor"))
        }
        return Iterator(base: paths.makeAsyncIterator())
    }
}
