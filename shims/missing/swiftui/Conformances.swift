// Conformances SwiftUI gained after iOS 16 to protocols it already had (or that the widget shim declares).
import SwiftUI

extension Double: @retroactive Animatable {
    public var animatableData: Double {
        get { self }
        set { self = newValue }
    }
}

extension CGFloat: @retroactive Animatable {
    public var animatableData: CGFloat {
        get { self }
        set { self = newValue }
    }
}

// Control Center does not exist on iOS 16; this only gives a WidgetBundle something to hold.
@available(iOS 18.0, *)
@frozen public struct EmptyControlWidgetConfiguration: ControlWidgetConfiguration {
    public typealias Body = EmptyControlWidgetConfiguration
    public init() {}
    public var body: EmptyControlWidgetConfiguration { return self }
}

extension Never: @retroactive ShapeStyle {}

// The protocol WidgetKit's control templates conform to. Its requirements involving iOS 18 types are absent.
@available(iOS 18.0, *)
@MainActor public protocol ControlWidgetTemplate {
    associatedtype Body: ControlWidgetTemplate
    var body: Body { get }
    static var _controlType: any Any.Type { get }
}
