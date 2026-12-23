// Needs the Cells slice stub UIBackgroundConfiguration: only compiled in the whole-module build (like HostLate_*).
// Controls slice: UIDocumentViewController.LaunchOptions.background.
//
// UIBackgroundConfiguration is the Cells slice's stub of the overlay struct (SwiftUICore). iOS 16 has no
// UIDocumentViewController, so the value is only remembered on the launch options object.
import Foundation
import SwiftUICore

private let controlsLaunchBackgroundKey = controlsKey()

@available(iOS 18.0, macCatalyst 18.0, *)
extension UIDocumentViewController.LaunchOptions {
    public var background: SwiftUICore.UIBackgroundConfiguration {
        get { controlsStoredValue(self, controlsLaunchBackgroundKey) ?? SwiftUICore.UIBackgroundConfiguration.listPlainCell() }
        set { controlsSetStoredValue(self, controlsLaunchBackgroundKey, newValue) }
    }
}
