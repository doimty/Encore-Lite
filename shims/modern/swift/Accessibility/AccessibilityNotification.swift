// Module Accessibility: the iOS 17+ Swift notification API and the iOS 18 AccessibilitySettings additions on
// iOS 16. Notifications post through UIAccessibilityPostNotification (looked up at run time; the seam does not
// link UIKit). Announcement keeps the frozen NSAttributedString layout SwiftUI 27 inlines.
import Foundation

private typealias PostFunction = @convention(c) (UInt32, AnyObject?) -> Void
private let postFunction: PostFunction? = {
    guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "UIAccessibilityPostNotification") else { return nil }
    return unsafeBitCast(symbol, to: PostFunction.self)
}()

// UIAccessibilityNotifications values.
private let screenChanged: UInt32 = 1000
private let layoutChanged: UInt32 = 1001
private let announcement: UInt32 = 1008
private let pageScrolled: UInt32 = 1009

private protocol EncorePostable {
    var encoreNotification: UInt32 { get }
    var encoreArgument: AnyObject? { get }
}

public protocol _AccessibilityNotifications {
    associatedtype _Info
    func post()
}

extension _AccessibilityNotifications {
    public func post() {
        guard let value = self as? EncorePostable else { return }
        postFunction?(value.encoreNotification, value.encoreArgument)
    }
}

private func object(_ element: Any?) -> AnyObject? {
    guard let element else { return nil }
    return element as AnyObject
}

public enum AccessibilityNotification {
}

extension AccessibilityNotification {
    @frozen public struct Announcement: _AccessibilityNotifications {
        public typealias _Info = NSAttributedString
        @usableFromInline internal var _info: NSAttributedString

        public init(_ string: String) {
            _info = NSAttributedString(string: string)
        }

        public init(_ attributedString: NSAttributedString) {
            _info = attributedString
        }

        public init(_ attributedString: AttributedString) {
            _info = NSAttributedString(attributedString)
        }

        public func post() {
            postFunction?(announcement, _info)
        }
    }

    public struct PageScrolled: _AccessibilityNotifications, EncorePostable {
        public typealias _Info = NSAttributedString
        internal var _info: NSAttributedString

        public init(_ string: String) { _info = NSAttributedString(string: string) }
        public init(_ attributedString: NSAttributedString) { _info = attributedString }
        public init(_ attributedString: AttributedString) { _info = NSAttributedString(attributedString) }

        var encoreNotification: UInt32 { pageScrolled }
        var encoreArgument: AnyObject? { _info }
    }

    public struct LayoutChanged: _AccessibilityNotifications, EncorePostable {
        public typealias _Info = Any?
        internal var _info: Any?

        public init(_ element: Any? = nil) { _info = element }

        var encoreNotification: UInt32 { layoutChanged }
        var encoreArgument: AnyObject? { object(_info) }
    }

    public struct ScreenChanged: _AccessibilityNotifications, EncorePostable {
        public typealias _Info = Any?
        internal var _info: Any?

        public init(_ element: Any? = nil) { _info = element }

        var encoreNotification: UInt32 { screenChanged }
        var encoreArgument: AnyObject? { object(_info) }
    }
}

// iOS 16 has no separate animated-image switch; follow Reduce Motion for the state and its change notification.
@_silgen_name("$sSo21AccessibilitySettingsV0A0E21animatedImagesEnabledSbvgZ")
public func encoreAnimatedImagesEnabled() -> Bool {
    typealias Query = @convention(c) () -> Bool
    guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "UIAccessibilityIsReduceMotionEnabled") else { return true }
    return !unsafeBitCast(symbol, to: Query.self)()
}

@_silgen_name("$sSo21AccessibilitySettingsV0A0E42animatedImagesEnabledDidChangeNotificationSo18NSNotificationNameavgZ")
public func encoreAnimatedImagesChanged() -> NSNotification.Name {
    NSNotification.Name("UIAccessibilityReduceMotionStatusDidChangeNotification")
}

extension AccessibilityNotification.Announcement: EncorePostable {
    var encoreNotification: UInt32 { announcement }
    var encoreArgument: AnyObject? { _info }
}
