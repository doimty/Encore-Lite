// Swift-level pieces of libswift_Concurrency 6.x that iOS 16 lacks. Compiled with -module-abi-name Swift,
// the extension members get Apple's mangled names ($sScfsE...). Bodies are Apple's (swift-6.4.2
// stdlib/public/Concurrency/{Executor,PartialAsyncTask,Task+TaskExecutor}.swift), except where noted.
import _Concurrency

extension SerialExecutor {
  // Apple: fatalError("Unexpected isolation context, expected to be executing on \(Self.self)")
  public func checkIsolated() {
    fatalError("Unexpected isolation context, expected to be executing on \(Self.self)")
  }
  public func isIsolatingCurrentContext() -> Bool? { return nil }
  public func asUnownedSerialExecutor() -> UnownedSerialExecutor {
    unsafe UnownedSerialExecutor(ordinary: self)
  }
  public func isSameExclusiveExecutionContext(other: Self) -> Bool { return self === other }
}

// UnownedJob, Job and ExecutorJob are all one Builtin.Job pointer. The three conversion initializers
// (UnownedJob.init(_: ExecutorJob), UnownedJob.init(_: Job), ExecutorJob.init(_: UnownedJob)) compile to
// a bare `ret` in Apple's build (closure.py: 4 bytes), so an identity function with the same mangled
// name and one pointer-sized argument/result has the identical ABI.
@_silgen_name("$sScJyScJs11ExecutorJobVncfC")
public func _encore_UnownedJob_initExecutorJob(_ job: UInt) -> UInt { job }
@_silgen_name("$sScJyScJs3JobVncfC")
public func _encore_UnownedJob_initJob(_ job: UInt) -> UInt { job }
@_silgen_name("$ss11ExecutorJobVyABScJcfC")
public func _encore_ExecutorJob_initUnownedJob(_ job: UInt) -> UInt { job }

// Task executor preferences need runtime support that iOS 16 lacks (_pushTaskExecutorPreference).
// Degraded semantics: the operation runs unchanged on its normal executor, as if no preference were set.
public func withTaskExecutorPreference<T, Failure>(
  _ taskExecutor: (any TaskExecutor)?,
  isolation: isolated (any Actor)? = #isolation,
  operation: () async throws(Failure) -> T
) async throws(Failure) -> T {
  return try await operation()
}
