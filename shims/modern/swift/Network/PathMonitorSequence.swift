// iOS 17 made NWPathMonitor an AsyncSequence of paths (it starts monitoring when iterated). Apps build sequence
// adapters over it, which require the conformance to exist. `NetworkStub` is shims/modern/stubs/Network.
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
