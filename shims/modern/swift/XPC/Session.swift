// Overlay gaps (docs/modern/overlay-gaps.md): the XPCSession family (iOS 17).
//
// iOS 16 has XPCDictionary & co. (libswiftXPC) but no XPCSession. A session needs the iOS 17 XPC runtime
// (`xpc_session_*`), so every way of obtaining one fails: the initializer throws and callers take their error path
// ("service unavailable"). The remaining members exist so the types are complete; they are never reached through a
// live session.
//
// Compiled as EncoreXPCSeam with ABI name `XPC` (scripts/build_modern_compat.py, ABI_SEAMS): top-level types mangle as
// `3XPC...`, class methods get the resilient dispatch thunks (`Tj`) callers use.
import Foundation
import Dispatch
import XPC

public struct XPCRichError: Error, Sendable, CustomDebugStringConvertible {
    let reason: String

    init(_ reason: String) { self.reason = reason }

    public var canRetry: Bool { false }

    public var debugDescription: String { "XPCRichError(\(reason))" }
}

public struct XPCReceivedMessage {
    init() {}

    public func decode<T: Decodable>(as type: T.Type = T.self) throws -> T {
        throw XPCRichError("XPC messages cannot be received on iOS 16")
    }

    public var expectsReply: Bool { false }

    public var isSync: Bool { false }
}

public class XPCSession: @unchecked Sendable, CustomDebugStringConvertible {
    public struct InitializationOptions: OptionSet, Sendable {
        public let rawValue: UInt64

        public init(rawValue: UInt64) { self.rawValue = rawValue }

        public static let none = InitializationOptions([])
        public static let inactive = InitializationOptions(rawValue: 1 << 0)
        public static let privileged = InitializationOptions(rawValue: 1 << 1)
    }

    init() {}

    // Internal entry used by XPC listeners and by the system frameworks that wrap an existing connection.
    public convenience init(
        fromConnection connection: xpc_object_t,
        targetQueue: DispatchQueue? = nil,
        options: InitializationOptions = .none,
        incomingMessageHandler: ((XPCReceivedMessage) -> (any Encodable)?)? = nil,
        cancellationHandler: ((XPCRichError) -> Void)? = nil
    ) throws {
        throw XPCRichError("XPCSession is not available on iOS 16")
    }

    public func activate() throws {
        throw XPCRichError("XPCSession is not available on iOS 16")
    }

    public func cancel(reason: String) {}

    public func send<Message: Encodable>(_ message: Message) throws {
        throw XPCRichError("XPCSession is not available on iOS 16")
    }

    public var debugDescription: String { "XPCSession(unavailable)" }
}
