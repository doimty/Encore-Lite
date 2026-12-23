// Cells slice stand-ins (module SwiftUICore, never linked).
//
// Every type below mangles with the module name Apple's iOS 27 UIKit uses (`5UIKit...`, `21UIIntelligenceSupport...`):
// @_originallyDefinedIn makes the Swift mangler print the old module although the declaration lives here (and the stub
// module's ABI name is SwiftUI). Because the stub is never linked, none of these declarations produces a symbol in
// EncoreModern16; the Cells_*.swift files only *refer* to them, so references resolve at runtime against the types that
// iOS 16 already ships in /usr/lib/swift/libswiftUIKit.dylib (same mangled names as iOS 27 UIKit).
// Layouts are irrelevant: all of these are resilient (non frozen) in the real library.

// ---- Swift protocols --------------------------------------------------------------------------------------------
// UIKit.UIContentConfiguration: not class bound, no associated types (iOS 16 overlay and iOS 27 agree).
@available(iOS 13.0, *)
@_originallyDefinedIn(module: "UIKit", iOS 99.0)
public protocol UIContentConfiguration {}

// UIIntelligenceSupport.IntelligenceAppIntentsDataSourcePayloadProviding: Swift, not class bound, no iOS 16 provider.
@available(iOS 13.0, *)
@_originallyDefinedIn(module: "UIIntelligenceSupport", iOS 99.0)
public protocol IntelligenceAppIntentsDataSourcePayloadProviding {}

// ---- Structs that iOS 16's libswiftUIKit already defines ---------------------------------------------------------
// Only the members the seam calls or extends are declared; each is exported by the iOS 16 overlay under the same name.
@available(iOS 13.0, *)
@_originallyDefinedIn(module: "UIKit", iOS 99.0)
public struct UIBackgroundConfiguration {
  var _stub: Int = 0
  public init() {}
  public static func listPlainCell() -> UIBackgroundConfiguration { UIBackgroundConfiguration() }
  public static func listPlainHeaderFooter() -> UIBackgroundConfiguration { UIBackgroundConfiguration() }
}

@available(iOS 13.0, *)
@_originallyDefinedIn(module: "UIKit", iOS 99.0)
public struct UIListContentConfiguration {
  var _stub: Int = 0
  public init() {}
  public static func plainHeader() -> UIListContentConfiguration { UIListContentConfiguration() }
  public static func plainFooter() -> UIListContentConfiguration { UIListContentConfiguration() }
}

// iOS 16 layout: one stored reference (`_implWrapper: ObjCImplWrapper<UICollectionLayoutListConfiguration, ...>`).
@available(iOS 13.0, *)
@_originallyDefinedIn(module: "UIKit", iOS 99.0)
public struct UICollectionLayoutListConfiguration {
  var _stub: AnyObject? = nil
  public init() {}
}
