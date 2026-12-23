// Executor / SerialExecutor defaults and UnownedJob.init(_: ExecutorJob) that iOS 16's libswift_Concurrency
// (5.8) lacks. Compile with -module-abi-name Swift.
//
// iOS 16's Executor protocols have one requirement, enqueue(UnownedJob), and that is all the runtime calls.
// Newer code implements enqueue(consuming ExecutorJob) (or Job) and lets the UnownedJob requirement be this
// default. The other two requirement descriptors are NULL (Descriptors.s), so iOS 16 drops those witnesses
// from the table; ExecutorWitness.c reads them back from the client's conformance record.
//
// Apple's delegation chain is kept: UnownedJob -> ExecutorJob -> Job -> UnownedJob.
//
// UnownedJob, Job and ExecutorJob are each one Builtin.Job pointer, so UInt stands in for them in the
// signatures (the move-only types cannot be bit-cast).
import _Concurrency

@_silgen_name("encore_enqueue_dropped_witness")
private func _enqueueDroppedWitness(_ job: UInt, _ executor: UnsafeMutableRawPointer,
                                    _ witnessTable: UnsafeRawPointer, _ executorJob: Bool) -> Bool

@_silgen_name("swift_task_enqueueGlobal")
private func _enqueueGlobal(_ job: UInt)

extension Executor {
  private func _encoreForward(_ job: UInt, executorJob: Bool) {
    let existential: any Executor = self   // class-bound: (instance, witness table)
    let parts = unsafeBitCast(existential, to: (UnsafeMutableRawPointer, UnsafeRawPointer).self)
    withExtendedLifetime(existential) {
      // No dropped witness cannot happen (the client would not be using these defaults); never lose the job.
      if !_enqueueDroppedWitness(job, parts.0, parts.1, executorJob) { _enqueueGlobal(job) }
    }
  }

  // enqueue(_: UnownedJob): the client's enqueue(ExecutorJob), or its enqueue(Job) if that is all it has.
  @_silgen_name("$sScFsE7enqueueyyScJF")
  public func _encoreEnqueueUnownedJob(_ job: UInt) {
    _encoreForward(job, executorJob: true)
  }

  // enqueue(_: consuming Job): the UnownedJob requirement, as Apple's default does.
  @_silgen_name("$sScFsE7enqueueyys3JobVnF")
  public func _encoreEnqueueJob(_ job: UInt) {
    enqueue(unsafeBitCast(job, to: UnownedJob.self))
  }

  // enqueue(_: consuming ExecutorJob): Apple's default calls enqueue(Job). Not in the current import lists,
  // but a client that implements only enqueue(Job) reaches it through the UnownedJob default above.
  @_silgen_name("$sScFsE7enqueueyys11ExecutorJobVnF")
  public func _encoreEnqueueExecutorJob(_ job: UInt) {
    _encoreForward(job, executorJob: false)
  }
}

extension SerialExecutor {
  // Apple's default traps. The runtime only calls it from Swift 6 isolation checks, which iOS 16 does not
  // have; a direct call from app code cannot be verified here, so it does nothing.
  public func checkIsolated() {}
}

@_silgen_name("$sScJyScJs11ExecutorJobVncfC")
public func _encoreUnownedJobFromExecutorJob(_ job: UInt) -> UInt { job }
