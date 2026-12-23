import SwiftUI

// Control Center controls require iOS 18. Preserve their place in a
// mixed WidgetBundle without evaluating the control or its AppIntent.
@MainActor public protocol ControlWidgetConfiguration {
    associatedtype Body: ControlWidgetConfiguration
    var body: Body { get }
}

@MainActor public protocol ControlWidget {
    init()
    associatedtype Body: ControlWidgetConfiguration
    var body: Body { get }
}

public struct _ControlWidgetAdaptor<Base: ControlWidget>: Widget {
    nonisolated public init() {}
    nonisolated public init(_ base: Base) {}
    public var body: some WidgetConfiguration { EmptyWidgetConfiguration() }
}
