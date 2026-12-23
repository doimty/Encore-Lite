import Foundation
import SwiftUICore

// Cells slice: Swift extensions on Objective-C classes whose iOS 27 spelling takes Swift-only protocol existentials.
// iOS 16 has no counterpart for any of them, so the value is only remembered (nothing on iOS 16 would consume it).

private let cellsHeaderConfigurationKey = UnsafeMutablePointer<UInt8>.allocate(capacity: 1)
private let cellsFooterConfigurationKey = UnsafeMutablePointer<UInt8>.allocate(capacity: 1)

private final class CellsConfigurationBox {
  var value: (any SwiftUICore.UIContentConfiguration)?
  init(_ value: (any SwiftUICore.UIContentConfiguration)?) { self.value = value }
}

// UITabBarControllerSidebar (iOS 18, absent on iOS 16): header and footer content shown above/below the tab list.
@available(iOS 18.0, macCatalyst 18.0, *)
extension UITabBarController.Sidebar {
  public var headerContentConfiguration: (any SwiftUICore.UIContentConfiguration)? {
    get { (objc_getAssociatedObject(self, cellsHeaderConfigurationKey) as? CellsConfigurationBox)?.value }
    set {
      objc_setAssociatedObject(self, cellsHeaderConfigurationKey, CellsConfigurationBox(newValue), .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
    }
  }

  public var footerContentConfiguration: (any SwiftUICore.UIContentConfiguration)? {
    get { (objc_getAssociatedObject(self, cellsFooterConfigurationKey) as? CellsConfigurationBox)?.value }
    set {
      objc_setAssociatedObject(self, cellsFooterConfigurationKey, CellsConfigurationBox(newValue), .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
    }
  }
}

// Apple Intelligence "on-screen content" provider of lists (SwiftUI sets it from makeViewProvider, iOS 18+). Only Apple
// Intelligence reads it; iOS 16 has no consumer, and UIIntelligenceSupport does not exist there, so the value is neither
// stored nor boxed (boxing would need run-time metadata for the protocol, which no iOS 16 image provides). The provider
// belongs to SwiftUI's list coordinator, which keeps its own reference.
extension UITableView {
  public var _appIntentsDataSourcePayloadProvider: (any SwiftUICore.IntelligenceAppIntentsDataSourcePayloadProviding)? {
    get { nil }
    set {}
  }
}

extension UICollectionView {
  public var _appIntentsDataSourcePayloadProvider: (any SwiftUICore.IntelligenceAppIntentsDataSourcePayloadProviding)? {
    get { nil }
    set {}
  }
}
