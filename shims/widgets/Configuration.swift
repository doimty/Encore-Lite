import SwiftUI

@_silgen_name("encore_widget_disable_margins") private func encoreWidgetDisableMargins()

// iOS 16 hosts use the widget's existing layout. Preserve its concrete
// configuration and opaque result metadata when newer clients opt out of
// automatic margins or request a removable container background.
extension WidgetConfiguration {
    public func _contentMarginsDisabled() -> some WidgetConfiguration {
        encoreWidgetDisableMargins()
        return self
    }
    public func _containerBackgroundRemovable(_ removable: Bool) -> some WidgetConfiguration { self }
}
