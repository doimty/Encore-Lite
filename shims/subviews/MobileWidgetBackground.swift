#if ENCORE_MOBILE
import SwiftUI

// iOS 17 widgets (and the widget previews apps draw in their own UI) call
// `View.containerBackground(for:alignment:content:)`. iOS 16's SwiftUI has no such
// modifier: the weak import is NULL, and so is its opaque result type, which made
// the enclosing view's `Body` unresolvable.
//
// The placement (declared in Subview.swift) carries no state: clients size the value
// from metadata that cannot be found under the SwiftUI name on iOS 16, so these
// stand-ins neither read nor write any bytes of it.
extension ContainerBackgroundPlacement {
    @_silgen_name("$s7SwiftUI28ContainerBackgroundPlacementV9WidgetKitE6widgetACvgZ")
    public static func encoreWidgetPlacement() -> ContainerBackgroundPlacement { .init() }
}

extension View {
    // iOS 16 draws the background inside the view's own bounds, which is how a
    // widget's container background behaves when it is previewed in an app.
    @_silgen_name("$s7SwiftUI4ViewPAAE19containerBackground3for9alignment7contentQrAA09ContainerE9PlacementV_AA9AlignmentVqd__yXEtAaBRd__lF")
    public func encoreContainerBackgroundContent<V: View>(for placement: ContainerBackgroundPlacement, alignment: Alignment,
                                                   content: () -> V) -> some View {
        EncoreWidgetContainer(content: self, background: content(), alignment: alignment)
    }
}

@_silgen_name("encore_widget_state") private func encoreWidgetState() -> Int32

// In a widget, iOS 17 fills the whole widget with the container background and insets the content by 16 points
// unless the configuration opted out. Elsewhere (app previews) the background takes the content's size.
// The stored properties lay out exactly like the `ModifiedContent<Content, _BackgroundModifier<Background>>` that
// `background(alignment:content:)` returns, which some clients (Buffer's widgets) still treat this value as, so
// nothing may be added to them; which widget is being drawn is read in the body.
struct EncoreWidgetContainer<Content: View, Background: View>: View {
    let content: Content
    let background: Background
    let alignment: Alignment

    @ViewBuilder var body: some View {
        let state = encoreWidgetState()
        if state == 0 {
            content.background(alignment: alignment) { background }
        } else {
            EncoreWidgetMarginLayout(margin: state == 2 ? 16 : 0) { ZStack { content } }
                .background(alignment: alignment) { background }
        }
    }
}

// Fills the widget and centres the content inside the margins. Lock Screen widgets (under 100 points tall) get none.
struct EncoreWidgetMarginLayout: Layout {
    let margin: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let inset = bounds.height >= 100 ? margin : 0
        let inner = bounds.insetBy(dx: inset, dy: inset)
        for subview in subviews {
            subview.place(at: CGPoint(x: inner.midX, y: inner.midY), anchor: .center, proposal: ProposedViewSize(inner.size))
        }
    }
}

// WidgetKit's accented rendering for images. Without a widget host the images
// simply draw in full color.
public struct WidgetAccentedRenderingMode: Equatable, Sendable {
    let raw: Int8
}

extension WidgetAccentedRenderingMode {
    @_silgen_name("$s9WidgetKit0A21AccentedRenderingModeV8accentedACvgZ")
    public static func encoreAccented() -> WidgetAccentedRenderingMode { .init(raw: 0) }
    @_silgen_name("$s9WidgetKit0A21AccentedRenderingModeV11desaturatedACvgZ")
    public static func encoreDesaturated() -> WidgetAccentedRenderingMode { .init(raw: 2) }
    @_silgen_name("$s9WidgetKit0A21AccentedRenderingModeV9fullColorACvgZ")
    public static func encoreFullColor() -> WidgetAccentedRenderingMode { .init(raw: 3) }
    @_silgen_name("$s9WidgetKit0A21AccentedRenderingModeV19accentedDesaturatedACvgZ")
    public static func encoreAccentedDesaturated() -> WidgetAccentedRenderingMode { .init(raw: 1) }
}

extension Image {
    @_silgen_name("$s7SwiftUI5ImageV9WidgetKitE27widgetAccentedRenderingModeyQrAD0dghI0VSgF")
    public func encoreWidgetAccentedRenderingMode(_ mode: WidgetAccentedRenderingMode?) -> some View { self }
}
#endif
