#if ENCORE_MOBILE
import SwiftUI

// iOS 17 added Color(_: some ShapeStyle) for styles that resolve to Color.Resolved. Apps built with a recent SDK
// call it unguarded; returning a stand-in's zero gives an empty Color that crashes when drawn. Color.Resolved does
// not exist on iOS 16, so the only style that can satisfy the constraint here is Color itself.
extension Color {
    @_silgen_name("$s7SwiftUI5ColorVyACxcSHRzAA10ShapeStyleRzAC8ResolvedVAeaDPRtzlufC")
    public init<S: Hashable & ShapeStyle>(encoreStyle style: __owned S) {
        self = (style as? Color) ?? .primary
    }
}
#endif
