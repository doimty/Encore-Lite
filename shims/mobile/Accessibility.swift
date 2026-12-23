import UIKit
import SwiftUI

// iOS 16 has no separate animated-image switch. Use the device's motion
// preference consistently for initial state and for subsequent changes.
@_silgen_name("$sSo21AccessibilitySettingsV0A0E21animatedImagesEnabledSbvgZ")
public func encoreAnimatedImagesEnabled() -> Bool {
    !UIAccessibility.isReduceMotionEnabled
}

@_silgen_name("$sSo21AccessibilitySettingsV0A0E42animatedImagesEnabledDidChangeNotificationSo18NSNotificationNameavgZ")
public func encoreAnimationPreferenceChanged() -> NSNotification.Name {
    UIAccessibility.reduceMotionStatusDidChangeNotification
}

extension EnvironmentValues {
    public var encorePlayAnimatedImages: Bool {
        @_silgen_name("$s7SwiftUI17EnvironmentValuesV31accessibilityPlayAnimatedImagesSbvg")
        get { !accessibilityReduceMotion }
    }
}

// Map the new Swift notification values to UIKit's equivalent events,
// retaining the original target for VoiceOver focus.
public protocol FocusNotice {
    var element: Any? { get }
    var event: UIAccessibility.Notification { get }
}
public enum FocusNotifications {
    public struct LayoutChanged: FocusNotice {
        public let element: Any?
        public var event: UIAccessibility.Notification { .layoutChanged }
        @_silgen_name("$s13Accessibility0A12NotificationO13LayoutChangedVyAEypSgcfC")
        public init(_ element: Any?) { self.element = element }
    }
    public struct ScreenChanged: FocusNotice {
        public let element: Any?
        public var event: UIAccessibility.Notification { .screenChanged }
        @_silgen_name("$s13Accessibility0A12NotificationO13ScreenChangedVyAEypSgcfC")
        public init(_ element: Any?) { self.element = element }
    }
}
extension FocusNotice {
    @_silgen_name("$s13Accessibility01_A13NotificationsPAAE4postyyF")
    public func encorePost() {
        UIAccessibility.post(notification: event, argument: element)
    }
}
