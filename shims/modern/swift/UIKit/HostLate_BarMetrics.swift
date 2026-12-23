// Needs _UIBarButtonItemMetrics (Controls slice): only compiled in the whole-module build.
import Foundation
import SwiftUICore
// MARK: trait helpers that need the Controls-slice types
extension UITraitCollection {
  public var _barButtonItemMetrics: _UIBarButtonItemMetrics? { nil }
}
