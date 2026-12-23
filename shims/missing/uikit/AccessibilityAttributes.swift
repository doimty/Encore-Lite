// AttributeScopes.AccessibilityAttributes.AnnouncementPriorityAttribute (iOS 17). Built with module ABI name
// Accessibility, so the type mangles as if Accessibility declared it.
import Foundation
import Accessibility

extension AttributeScopes.AccessibilityAttributes {
    @frozen public enum AnnouncementPriorityAttribute: CodableAttributedStringKey,
                                                       MarkdownDecodableAttributedStringKey,
                                                       ObjectiveCConvertibleAttributedStringKey {
        public typealias Value = AnnouncementPriority
        public typealias ObjectiveCValue = NSString
        // The Objective-C attribute, so VoiceOver-facing NSAttributedStrings carry it.
        public static var name: String { "UIAccessibilitySpeechAttributeAnnouncementPriority" }
        public static let markdownName = "accessibilitySpeechAnnouncementPriority"

        public static func objectiveCValue(for value: AnnouncementPriority) throws -> NSString {
            switch value {
            case .low: return "UIAccessibilityPriorityLow"
            case .default: return "UIAccessibilityPriorityDefault"
            case .high: return "UIAccessibilityPriorityHigh"
            }
        }

        public static func value(for object: NSString) throws -> AnnouncementPriority {
            switch object as String {
            case "UIAccessibilityPriorityLow": return .low
            case "UIAccessibilityPriorityHigh": return .high
            default: return .default
            }
        }

        public enum AnnouncementPriority: String, Codable, Sendable {
            case low
            case `default`
            case high
        }
    }
}
