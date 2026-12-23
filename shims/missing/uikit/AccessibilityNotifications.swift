// AccessibilityNotification.Announcement (iOS 17). The protocol has the layout of EncoreIntents.FocusNotice
// (shims/mobile/Accessibility.swift), whose extension already provides Apple's post(): element, then event.
// The SDK's Accessibility module is not imported. Built with module ABI name Accessibility.
import Foundation

public protocol _AccessibilityNotifications {
    var element: Any? { get }
    var event: UInt32 { get }        // UIAccessibility.Notification
}

public enum AccessibilityNotification {}

extension AccessibilityNotification {
    public struct Announcement: _AccessibilityNotifications {
        let text: NSAttributedString
        public var element: Any? { text }
        public var event: UInt32 { 1008 }      // UIAccessibilityAnnouncementNotification

        public init(_ announcement: String) { text = NSAttributedString(string: announcement) }
        public init(_ announcement: AttributedString) { text = NSAttributedString(announcement) }
    }
}
