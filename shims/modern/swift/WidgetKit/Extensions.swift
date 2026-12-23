// Overlay gaps (docs/modern/overlay-gaps.md): WidgetKit's extensions of SwiftUI types (iOS 17/18).
//
// Compiled as EncoreWidgetKitSeam with ABI name `WidgetKit`, against the stand-in SwiftUICore module (shims/modern/uikit/stub,
// WidgetKit_Types.swift): the SwiftUI types are the iOS 27 ones relinked into /usr/lib/encore27, bound at load time
// (modern_WidgetKit.o is exempt from the iOS 16 SwiftUI guard like modern_UIKit.o). Widget configuration modifiers only
// annotate a configuration for the widget host (WidgetKit 27); nothing on iOS 16 reads those annotations, so the
// modifiers return their receiver.
import Foundation
import SwiftUICore

public struct WidgetAccentedRenderingMode: Hashable, Sendable {
    let rawValue: Int

    init(rawValue: Int) { self.rawValue = rawValue }

    public static let accented = WidgetAccentedRenderingMode(rawValue: 0)
    public static let accentedDesaturated = WidgetAccentedRenderingMode(rawValue: 1)
    public static let desaturated = WidgetAccentedRenderingMode(rawValue: 2)
    public static let fullColor = WidgetAccentedRenderingMode(rawValue: 3)
}

extension WidgetConfiguration {
    public func _contentMarginsDisabled() -> some WidgetConfiguration { self }

    public func _containerBackgroundRemovable(_ removable: Bool) -> some WidgetConfiguration { self }
}

extension ControlWidgetConfiguration {
    public func description(_ description: LocalizedStringResource) -> some ControlWidgetConfiguration { self }

    public func displayName(_ displayName: LocalizedStringResource) -> some ControlWidgetConfiguration { self }
}

extension ContainerBackgroundPlacement {
    // There is no widget container on iOS 16 (a widget's view tree is hosted by the system process); the nearest
    // placement SwiftUI 27 has is the navigation container.
    public static var widget: ContainerBackgroundPlacement { .navigation }
}

extension Image {
    // Rendering modes of a widget in accented/tinted mode; the image is shown unchanged.
    public func widgetAccentedRenderingMode(_ renderingMode: WidgetAccentedRenderingMode?) -> some View { self }
}
