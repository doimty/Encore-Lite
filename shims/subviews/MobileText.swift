#if ENCORE_MOBILE
import SwiftUI

// iOS 18 inlines View.textRenderer into the client. Its frozen modifier
// stores exactly the renderer. Keep the generic parameter and conformance
// so Swift can instantiate the app's ModifiedContent, but let iOS 16 draw
// the original Text with all its existing links and accessibility actions.
@frozen public struct _TextRendererViewModifier<Renderer: TextRenderer>: ViewModifier {
    public var renderer: Renderer
    public func body(content: Content) -> some View { content }
}

// Match the witness order, including the inherited Animatable conformance.
// The iOS 16 drawing path never constructs a custom layout or text proxy.
public struct RendererLayout {}
public struct RendererProxy {}
public protocol TextRenderer: Animatable {
    func draw(layout: RendererLayout, in context: inout GraphicsContext)
    func sizeThatFits(proposal: ProposedViewSize, text: RendererProxy) -> CGSize
    var displayPadding: EdgeInsets { get }
}
public protocol TextAttribute: Hashable {}

extension Text {
    @_silgen_name("$s7SwiftUI4TextV15customAttributeyACxAA0cE0RzlF")
    public func encoreCustomAttribute<T: TextAttribute>(_ value: T) -> Text { self }

    @_silgen_name("$s7SwiftUI4TextV19typesettingLanguage_9isEnabledAC10Foundation6LocaleV0E0V_SbtF")
    public func encoreTextLanguage(_ language: Locale.Language, isEnabled: Bool) -> Text { self }
}
#endif
