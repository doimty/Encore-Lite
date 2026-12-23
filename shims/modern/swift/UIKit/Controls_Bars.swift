// Controls slice: bar button items, navigation item additions and bar metrics that iOS 16 does not have.
//
// Navigation visuals stay iOS 16 style: badges, minimization and glass overrides are stored so SwiftUI can read
// them back, but iOS 16 UIKit does not draw them.
import Foundation
import CoreGraphics
import SwiftUICore

// MARK: - UIBarMinimization (iOS 27)

@available(iOS 27.0, macCatalyst 27.0, tvOS 27.0, *)
public struct UIBarMinimization: Hashable, Sendable {
    public var minimizationBehavior: UIBarMinimizationBehavior
    public var safeAreaAdjustment: UIBarMinimizationSafeAreaAdjustment
    public var restorationBehavior: UIBarMinimizationRestorationBehavior

    public init() {
        minimizationBehavior = UIBarMinimizationBehavior(rawValue: 0)!
        safeAreaAdjustment = UIBarMinimizationSafeAreaAdjustment(rawValue: 0)!
        restorationBehavior = UIBarMinimizationRestorationBehavior(rawValue: 0)!
    }
}

private let controlsMinimizationKey = controlsKey()

@available(iOS 27.0, macCatalyst 27.0, tvOS 27.0, *)
extension UINavigationItem {
    // iOS 16 navigation bars never minimize; the value is kept for read-back.
    public var navigationBarMinimization: UIBarMinimization {
        get { controlsStoredValue(self, controlsMinimizationKey) ?? UIBarMinimization() }
        set { controlsSetStoredValue(self, controlsMinimizationKey, newValue) }
    }
}

// MARK: - UIBarButtonItem additions

private let controlsLargeBarMetricsKey = controlsKey()
private let controlsOverrideGlassKey = controlsKey()
private let controlsBadgeKey = controlsKey()

extension UIBarButtonItem {
    // Bar metrics are iOS 26+ glass layout details; remembered so SwiftUI reads back what it set.
    public var _prefersLargeBarMetrics: Bool {
        get { controlsStoredValue(self, controlsLargeBarMetricsKey) ?? false }
        set { controlsSetStoredValue(self, controlsLargeBarMetricsKey, newValue) }
    }

    // Glass material override (iOS 26): iOS 16 has no glass, so the value is only stored.
    public var _overrideGlass: _Glass? {
        get { controlsStoredValue(self, controlsOverrideGlassKey) }
        set { controlsSetStoredValue(self, controlsOverrideGlassKey, newValue) }
    }
}

@available(iOS 26.0, macCatalyst 26.0, *)
extension UIBarButtonItem {
    @MainActor public struct Badge: Equatable {
        enum Content: Equatable {
            case count(Int)
            case string(String)
            case indicator
        }

        let content: Content
        @MainActor public var foregroundColor: UIColor?
        @MainActor public var backgroundColor: UIColor?
        @MainActor public var font: UIFont?

        init(content: Content) {
            self.content = content
        }

        @MainActor public static func count(_ count: Int) -> UIBarButtonItem.Badge { Badge(content: .count(count)) }
        @MainActor public static func string(_ string: String) -> UIBarButtonItem.Badge { Badge(content: .string(string)) }
        @MainActor public static func indicator() -> UIBarButtonItem.Badge { Badge(content: .indicator) }

        @MainActor public var stringValue: String? {
            switch content {
            case .count(let count): return String(count)
            case .string(let string): return string
            case .indicator: return nil
            }
        }

        nonisolated public static func == (a: UIBarButtonItem.Badge, b: UIBarButtonItem.Badge) -> Bool {
            a.content == b.content
                && MainActor.assumeIsolated { a.foregroundColor == b.foregroundColor && a.backgroundColor == b.backgroundColor && a.font == b.font }
        }
    }

    // iOS 16 bar buttons have no badge; the value is stored for read-back.
    @MainActor public var badge: UIBarButtonItem.Badge? {
        get { controlsStoredValue(self, controlsBadgeKey) }
        set { controlsSetStoredValue(self, controlsBadgeKey, newValue) }
    }
}

@available(iOS 26.0, macCatalyst 26.0, *)
extension UIBarButtonItem.Badge: Sendable {}

// MARK: - UIBarButtonItemVisibilityPriority (iOS 27)

@available(iOS 27.0, macCatalyst 27.0, tvOS 27.0, *)
extension UIBarButtonItemVisibilityPriority {
    // Priorities are plain integers; one step on either side of `other` keeps the relative ordering.
    public init(lowerThan other: UIBarButtonItemVisibilityPriority) {
        self.init(rawValue: other.rawValue - 1)
    }

    public init(higherThan other: UIBarButtonItemVisibilityPriority) {
        self.init(rawValue: other.rawValue + 1)
    }
}

// MARK: - _UIBarButtonItemMetrics

/// Metrics the hosting bar reports through `UITraitCollection._barButtonItemMetrics`.
public struct _UIBarButtonItemMetrics: Equatable {
    public let imageItemInternalPadding: Double
    public let textItemInternalPadding: Double
    public let customViewInternalPadding: Double
    public let minimumWidth: Double

    public init(imageItemInternalPadding: Double, textItemInternalPadding: Double, customViewInternalPadding: Double, minimumWidth: Double) {
        self.imageItemInternalPadding = imageItemInternalPadding
        self.textItemInternalPadding = textItemInternalPadding
        self.customViewInternalPadding = customViewInternalPadding
        self.minimumWidth = minimumWidth
    }
}
