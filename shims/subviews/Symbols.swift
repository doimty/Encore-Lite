import SwiftUI
import UIKit

// Symbols.framework arrived in iOS 17. Keep the underlying destination
// image on iOS 16 and use the ordinary opacity transition when it changes.
public protocol SymbolEffect: Hashable, Sendable {}
@_marker public protocol ContentTransitionSymbolEffect {}
public struct ReplaceSymbolEffect: SymbolEffect, ContentTransitionSymbolEffect {
    public init() {}
}
public struct AutomaticSymbolEffect: SymbolEffect, ContentTransitionSymbolEffect {
    public init() {}
}
public struct SymbolEffectOptions: Hashable, Sendable {
    let rate: Double
    public static var `default`: Self { .init(rate: 1) }
    public static func speed(_ speed: Double) -> Self { .init(rate: speed) }
}

extension ContentTransition {
    @_silgen_name("$s7SwiftUI17ContentTransitionV12symbolEffect_7optionsACx_7Symbols06SymbolF7OptionsVtAF0cdiF0RzAF0iF0RzlFZ")
    public static func encoreSymbolEffect<E: ContentTransitionSymbolEffect & SymbolEffect>(
        _ effect: E, options: SymbolEffectOptions
    ) -> ContentTransition { .opacity }
}
