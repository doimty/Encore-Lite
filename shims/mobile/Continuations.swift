// Swift 6 isolation-taking variants of the continuation APIs and
// TaskLocal.withValueImpl, which iOS 16's libswift_Concurrency lacks. They
// forward to the iOS 16 entry points, which run the body on the caller's
// executor (@_unsafeInheritExecutor), matching the isolated variants.

@_unsafeInheritExecutor
@_silgen_name("$ss23withCheckedContinuation8function_xSS_yScCyxs5NeverOGXEtYalF")
func _encLegacyCheckedContinuation<T>(
    function: String, _ body: (CheckedContinuation<T, Never>) -> Void
) async -> T

@_unsafeInheritExecutor
@_silgen_name("$ss31withCheckedThrowingContinuation8function_xSS_yScCyxs5Error_pGXEtYaKlF")
func _encLegacyCheckedThrowingContinuation<T>(
    function: String, _ body: (CheckedContinuation<T, any Error>) -> Void
) async throws -> T

@_silgen_name("$ss23withCheckedContinuation9isolation8function_xScA_pSgYi_SSyScCyxs5NeverOGXEtYalF")
public func _encoreWithCheckedContinuation<T>(
    isolation: isolated (any Actor)?, function: String,
    _ body: (CheckedContinuation<T, Never>) -> Void
) async -> T {
    await _encLegacyCheckedContinuation(function: function, body)
}

@_silgen_name("$ss31withCheckedThrowingContinuation9isolation8function_xScA_pSgYi_SSyScCyxs5Error_pGXEtYaKlF")
public func _encoreWithCheckedThrowingContinuation<T>(
    isolation: isolated (any Actor)?, function: String,
    _ body: (CheckedContinuation<T, any Error>) -> Void
) async throws -> T {
    try await _encLegacyCheckedThrowingContinuation(function: function, body)
}

extension TaskLocal {
    @_silgen_name("$ss9TaskLocalC9withValue_9operation4file4lineqd__x_qd__yYaKXESSSutYaKlF")
    final func _encLegacyWithValue<R>(
        _ value: Value, operation: () async throws -> R, file: String, line: UInt
    ) async throws -> R

    @_silgen_name("$ss9TaskLocalC13withValueImpl_9operation9isolation4file4lineqd__xn_qd__yYaKXEScA_pSgYiSSSutYaKlF")
    public func _encoreWithValueImpl<R>(
        _ valueDuringOperation: __owned Value,
        operation: () async throws -> R,
        isolation: isolated (any Actor)?,
        file: String, line: UInt
    ) async throws -> R {
        try await _encLegacyWithValue(valueDuringOperation, operation: operation, file: file, line: line)
    }
}
