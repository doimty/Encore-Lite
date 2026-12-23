import _Concurrency

// Both runtimes pass an inout task-group handle. Drain results at scope
// exit with the native iOS 16 structured-concurrency API.
@_silgen_name("$ss23withDiscardingTaskGroup9returning9isolation4bodyxxm_ScA_pSgYixs0bcD0VzYaXEtYalF")
public func encoreDiscarding<Result>(
    returning: Result.Type, isolation: isolated (any Actor)?,
    body: (inout TaskGroup<Void>) async -> Result
) async -> Result {
    await withTaskGroup(of: Void.self, returning: Result.self) { group in
        await body(&group)
    }
}

@_silgen_name("$ss31withThrowingDiscardingTaskGroup9returning9isolation4bodyxxm_ScA_pSgYixs0bcdE0Vys5Error_pGzYaKXEtYaKlF")
public func encoreThrowingDiscarding<Result>(
    returning: Result.Type, isolation: isolated (any Actor)?,
    body: (inout ThrowingTaskGroup<Void, any Error>) async throws -> Result
) async throws -> Result {
    try await withThrowingTaskGroup(of: Void.self, returning: Result.self) { group in
        let result = try await body(&group)
        while let _ = try await group.next() {}
        return result
    }
}

extension TaskGroup where ChildTaskResult == Void {
    @_silgen_name("$ss19DiscardingTaskGroupV9cancelAllyyF")
    public func encoreCancelDiscarding() { cancelAll() }

    // Clients that create the discarding group themselves wait for its children through this.
    @_silgen_name("$ss19DiscardingTaskGroupV22awaitAllRemainingTasksyyYaKF")
    public mutating func encoreAwaitAllDiscarding() async throws { await waitForAll() }
}
extension ThrowingTaskGroup where ChildTaskResult == Void, Failure == any Error {
    @_silgen_name("$ss27ThrowingDiscardingTaskGroupV9cancelAllyyF")
    public func encoreCancelThrowingDiscarding() { cancelAll() }
}
