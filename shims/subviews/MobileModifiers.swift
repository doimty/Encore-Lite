#if ENCORE_MOBILE
import SwiftUI

// Apps built with a recent SDK compile both sides of availability checks into
// `View.task` and `View.tag`: the new modifier on the newest OS and the older
// one everywhere else. The running OS always takes the older branch, but the
// app still needs the new modifier *types* to build the metadata of the
// result (`_ConditionalContent<ModifiedContent<…, New>, ModifiedContent<…, Old>>`).
// A missing type yields NULL metadata and SwiftUI traps while instantiating it.
//
// These stand-ins keep the names, generic shape, layout and initializers the
// apps use and apply the equivalent iOS 16 modifier when asked to render.

/// `_TagTraitWritingModifier` is frozen in the SDK, so its layout is fixed.
@frozen public struct _TagTraitWritingModifier<TagValue: Hashable>: ViewModifier {
    public let tag: TagValue
    public let includeOptional: Bool
    @inlinable public init(tag: TagValue, includeOptional: Bool) {
        self.tag = tag
        self.includeOptional = includeOptional
    }
    public func body(content: Content) -> some View { content.tag(tag) }
}

// Both task modifiers are resilient: clients reach them only through the
// initializer below and the type's metadata.
@available(iOS 18.0, *)
public struct _TaskModifier2: ViewModifier {
    let priority: TaskPriority
    let action: @Sendable () async -> Void

    nonisolated public init(name: String, executorPreference taskExecutor: (any TaskExecutor)?, priority: TaskPriority,
                action: sending @escaping @isolated(any) () async -> Void) {
        self.priority = priority
        nonisolated(unsafe) let run = action
        self.action = { await run() }
    }
    public func body(content: Content) -> some View { content.task(priority: priority, action) }
}

@available(iOS 18.0, *)
public struct _TaskValueModifier2<ID: Equatable>: ViewModifier {
    let id: ID
    let priority: TaskPriority
    let action: @Sendable () async -> Void

    nonisolated public init(id: ID, name: String, executorPreference taskExecutor: (any TaskExecutor)?, priority: TaskPriority,
                action: sending @escaping @isolated(any) () async -> Void) {
        self.id = id
        self.priority = priority
        nonisolated(unsafe) let run = action
        self.action = { await run() }
    }
    public func body(content: Content) -> some View { content.task(id: id, priority: priority, action) }
}
#endif
