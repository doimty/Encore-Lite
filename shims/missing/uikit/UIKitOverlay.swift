// Additions to types UIKit's iOS 16 Swift overlay already has. Apple's names are given explicitly.
import UIKit

extension UIBackgroundConfiguration {
    // iOS 18's listCell() is the plain list cell background of iOS 14.
    @_silgen_name("$s5UIKit25UIBackgroundConfigurationV8listCellACyFZ")
    public static func encoreListCell() -> UIBackgroundConfiguration { .listPlainCell() }
}
