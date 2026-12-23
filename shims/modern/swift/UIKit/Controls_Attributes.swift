// Controls slice: AdaptiveImageGlyph bridge and (optional) AttributeScopes.UIKitAttributes.adaptiveImageGlyph.
//
// iOS 16's libswiftUIKit already exports AttributeScopes.UIKitAttributes with every attribute SwiftUI 27 uses
// except adaptiveImageGlyph, and EncoreModern16 re-exports that library. A second UIKitAttributes defined here
// would be a second copy of the type with different metadata, so the scope and its attribute enums are NOT
// defined by default. The two initializers below are plain extensions and are always built.
import Foundation
import CoreGraphics

@available(macOS 15.0, iOS 18.0, macCatalyst 18.0, tvOS 18.0, watchOS 11.0, visionOS 2.0, *)
extension AttributedString.AdaptiveImageGlyph {
    public init(_ nsAdaptiveImageGlyph: NSAdaptiveImageGlyph) {
        self.init(imageContent: nsAdaptiveImageGlyph.imageContent)
    }
}

@available(macOS 15.0, iOS 18.0, macCatalyst 18.0, tvOS 18.0, watchOS 11.0, visionOS 2.0, *)
extension NSAdaptiveImageGlyph {
    convenience public init(_ adaptiveImageGlypth: AttributedString.AdaptiveImageGlyph) {
        self.init(imageContent: adaptiveImageGlypth.imageContent)
    }
}

// The five symbols for AdaptiveImageGlyphAttribute and the scope's `adaptiveImageGlyph` member can only be
// produced by declaring `AttributeScopes.UIKitAttributes` (a type nested in an extension of Foundation's
// AttributeScopes, which cannot be stubbed with @_originallyDefinedIn). The block below does that with the
// least possible surface: a scope holding only adaptiveImageGlyph. Its own symbols (UIKitAttributes type
// metadata, nominal type descriptor and AttributeScope conformance) duplicate the overlay's and must be kept out
// of the link with `-unexported_symbols_list shims/modern/uikit/Controls_UIKitAttributes.unexport`, so
// the overlay's complete UIKitAttributes stays the one the runtime sees.
// Off by default: build with -D ENCORE_CONTROLS_UIKITATTRIBUTES_SHADOW to include it.
#if ENCORE_CONTROLS_UIKITATTRIBUTES_SHADOW

@available(macOS 15.0, iOS 18.0, macCatalyst 18.0, tvOS 18.0, watchOS 11.0, visionOS 2.0, *)
extension AttributeScopes {
    public struct UIKitAttributes: AttributeScope {
        public let adaptiveImageGlyph: AttributeScopes.UIKitAttributes.AdaptiveImageGlyphAttribute
        public typealias DecodingConfiguration = AttributeScopeCodableConfiguration
        public typealias EncodingConfiguration = AttributeScopeCodableConfiguration
    }
}

@available(macOS 15.0, iOS 18.0, macCatalyst 18.0, tvOS 18.0, watchOS 11.0, visionOS 2.0, *)
extension AttributeScopes.UIKitAttributes {
    @frozen public enum AdaptiveImageGlyphAttribute: CodableAttributedStringKey, ObjectiveCConvertibleAttributedStringKey {
        public typealias Value = AttributedString.AdaptiveImageGlyph
        public typealias ObjectiveCValue = NSAdaptiveImageGlyph
        public static let name = "CTAdaptiveImageGlyph"
        public static var inheritedByAddedText: Bool = false
        public static var runBoundaries: AttributedString.AttributeRunBoundaries? { .character("\u{FFFC}") }
        public static func objectiveCValue(for value: AttributedString.AdaptiveImageGlyph) throws -> NSAdaptiveImageGlyph {
            NSAdaptiveImageGlyph(value)
        }
        public static func value(for object: NSAdaptiveImageGlyph) throws -> AttributedString.AdaptiveImageGlyph {
            AttributedString.AdaptiveImageGlyph(object)
        }
        public static func encode(_ value: AttributedString.AdaptiveImageGlyph, to encoder: any Encoder) throws {
            var container = encoder.singleValueContainer()
            try container.encode(value.imageContent)
        }
        public static func decode(from decoder: any Decoder) throws -> AttributedString.AdaptiveImageGlyph {
            AttributedString.AdaptiveImageGlyph(imageContent: try decoder.singleValueContainer().decode(Data.self))
        }
    }
}

#endif
