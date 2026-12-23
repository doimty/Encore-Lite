// Declaration of Swift 6.0's UnownedTaskExecutor (swift-6.4.2 stdlib/public/Concurrency/Executor.swift), compiled
// with -module-abi-name Swift so the compiler emits Apple's nominal type descriptor ($ss19UnownedTaskExecutorVMn).
//
// NOT done here: the TaskExecutor protocol itself ($sSchMp, $sSchScFTb, $sSch...Tq). The compiler only uses the
// `Sch` standard substitution for a protocol declared in a module literally *named* _Concurrency; declared from
// this module it mangles as $ss12TaskExecutorP... and word substitutions differ, so the names do not match.
import Builtin
import _Concurrency

@unsafe
@frozen
public struct UnownedTaskExecutor: Sendable {
  @usableFromInline
  internal var executor: Builtin.Executor
  @inlinable
  public init(_ executor: Builtin.Executor) { unsafe self.executor = executor }
}
