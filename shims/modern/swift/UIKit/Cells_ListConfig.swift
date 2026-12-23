import Foundation
import SwiftUICore

// Cells slice, Swift part.
//
// iOS 16.7's /usr/lib/swift/libswiftUIKit.dylib (re-exported by EncoreModern16) already defines the Swift structs and
// protocols of the list/cell configuration cluster (UICellAccessory, UIListContentConfiguration, UIBackgroundConfiguration,
// UICellConfigurationState, UIViewConfigurationState, UIListSeparatorConfiguration, UICollectionLayoutListConfiguration,
// UIContentConfiguration, UIContentView, UIConfigurationState, UINavigationItemRenameDelegate) with the same mangled names
// iOS 27 uses, so 134 of the 149 slice symbols exist already. Defining a type a second time would shadow the overlay's
// nominal type descriptor and metadata and split every type in two. Hence this file only adds what the overlay lacks,
// as extensions of stand-ins from stub/Cells_Protocols.swift (stub types mangle as `UIKit.X`, are never linked, and
// resolve to the overlay's real types at run time).

// ---- UIBackgroundConfiguration.listCell / listHeader / listFooter (iOS 18+ spellings) ---------------------------------
// iOS 27: +listCellConfiguration and +listHeaderConfiguration/+listFooterConfiguration build the *plain* list defaults and
// only tag a style identifier (11/12/13) that iOS 16 does not have. The iOS 16 equivalents are listPlainCell() and
// listPlainHeaderFooter().
extension SwiftUICore.UIBackgroundConfiguration {
  public static func listCell() -> SwiftUICore.UIBackgroundConfiguration { listPlainCell() }
  public static func listHeader() -> SwiftUICore.UIBackgroundConfiguration { listPlainHeaderFooter() }
  public static func listFooter() -> SwiftUICore.UIBackgroundConfiguration { listPlainHeaderFooter() }
}

// ---- UIListContentConfiguration.header() / footer() -----------------------------------------------------------------
// iOS 27 +headerConfiguration/+footerConfiguration = _defaultPlainHeader/FooterConfiguration plus a style tag, i.e. the
// iOS 16 plainHeader()/plainFooter().
extension SwiftUICore.UIListContentConfiguration {
  public static func header() -> SwiftUICore.UIListContentConfiguration { plainHeader() }
  public static func footer() -> SwiftUICore.UIListContentConfiguration { plainFooter() }
}

// ---- UICollectionLayoutListConfiguration.contentHuggingElements / _hasCompactSectionSpacing ---------------------------
// iOS 18/27 list layout settings that iOS 16's compositional list layout has no equivalent for (SwiftUI sets them for
// section headers that should hug their content and for the compact spacing of the new list look). They are remembered so
// that read-modify-write sequences (`contentHuggingElements.insert(...)`) behave, but they do not change layout on iOS 16.
// The iOS 16 struct is a single reference to an ObjCImplWrapper that is replaced by a copy whenever another property is
// mutated, so values live as associated objects on that wrapper.
private let cellsHuggingKey = UnsafeMutablePointer<UInt8>.allocate(capacity: 1)
private let cellsCompactKey = UnsafeMutablePointer<UInt8>.allocate(capacity: 1)

private func cellsWrapper(of value: inout SwiftUICore.UICollectionLayoutListConfiguration) -> AnyObject? {
  guard MemoryLayout<SwiftUICore.UICollectionLayoutListConfiguration>.size == MemoryLayout<UnsafeRawPointer>.size else { return nil }
  return withUnsafeMutableBytes(of: &value) { raw -> AnyObject? in
    guard let word = raw.load(as: UnsafeRawPointer?.self) else { return nil }
    return Unmanaged<AnyObject>.fromOpaque(word).takeUnretainedValue()
  }
}

extension SwiftUICore.UICollectionLayoutListConfiguration {
  public struct ContentHuggingElements: OptionSet {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let supplementaryHeader = ContentHuggingElements(rawValue: 1 << 0)
  }

  public var contentHuggingElements: ContentHuggingElements {
    get {
      var copy = self
      guard let wrapper = cellsWrapper(of: &copy) else { return [] }
      let stored = objc_getAssociatedObject(wrapper, cellsHuggingKey) as? NSNumber
      return ContentHuggingElements(rawValue: stored?.intValue ?? 0)
    }
    set {
      guard let wrapper = cellsWrapper(of: &self) else { return }
      objc_setAssociatedObject(wrapper, cellsHuggingKey, NSNumber(value: newValue.rawValue), .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
    }
  }

  public var _hasCompactSectionSpacing: Bool {
    get {
      var copy = self
      guard let wrapper = cellsWrapper(of: &copy) else { return false }
      return (objc_getAssociatedObject(wrapper, cellsCompactKey) as? NSNumber)?.boolValue ?? false
    }
    set {
      guard let wrapper = cellsWrapper(of: &self) else { return }
      objc_setAssociatedObject(wrapper, cellsCompactKey, NSNumber(value: newValue), .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
    }
  }
}
