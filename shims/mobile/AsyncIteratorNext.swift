// Swift 6 default implementation of AsyncIteratorProtocol.next(isolation:),
// which iOS 16's libswift_Concurrency lacks. Swift 6 clients call it directly
// for iterators that only implement next(). On iOS 16, `Failure` resolves to
// `any Error` (see AssociatedWitness.c), matching the untyped next() it wraps.
// The Failure descriptors are weak references here because they are newer
// than this module's deployment target.
@available(iOS 18.0, macCatalyst 18.0, macOS 15.0, *)
extension AsyncIteratorProtocol {
    @_silgen_name("$sScIsE4next9isolation7ElementQzSgScA_pSgYi_tYa7FailureQzYKF")
    public mutating func _encoreNextIsolated(isolation actor: isolated (any Actor)?) async throws(Failure) -> Element? {
        do {
            return try await next()
        } catch {
            throw error as! Failure
        }
    }
}
