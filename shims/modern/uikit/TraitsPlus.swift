// Modern (iOS 27 SwiftUI) additions to the trait seam. Compiled in the SAME swiftc invocation as shims/trait-storage/Traits.swift
// (module UIKit, -import-objc-header shims/modern/uikit/TraitsPlus.h, catalyst target, -I <work> for UIKitSwiftUIStub).
import Foundation
import ObjectiveC
import SwiftUICore

// MARK: new trait definitions (UIKit 27)
public struct _UITraitHDRHeadroomUsage : UITraitDefinition {
  public static let defaultValue: _UIHDRHeadroomUsage = _UIHDRHeadroomUsage(rawValue: 0)!
  public init() {}
}
public struct UITraitNavigationTitleAlignment : UITraitDefinition {
  public static let defaultValue: UINavigationItemTitleAlignment = UINavigationItemTitleAlignment(rawValue: 0)!
  public init() {}
}
public struct _UITraitGlassContainerMorphTarget : UITraitDefinition {
  public static let defaultValue: UIView? = nil
  public init() {}
}
public struct UITraitSceneCaptureState : UITraitDefinition {
  public static let defaultValue: UISceneCaptureState = .unspecified
  public static let _defaultValueRepresentsUnspecified: Bool = true
  public init() {}
}
public struct UITraitSystemPrefersReducedResourceUsage : UITraitDefinition {
  public static let defaultValue: Bool = false
  public init() {}
}
public struct UITraitPresentationSemanticContext : UITraitDefinition {
  public static let defaultValue: _UIUserInterfacePresentationSemanticContext = _UIUserInterfacePresentationSemanticContext(rawValue: 0)!
  public static let _defaultValueRepresentsUnspecified: Bool = true
  public init() {}
}
public struct _UITraitWindowSceneActivationInteractionPolicy : UITraitDefinition {
  public static let defaultValue: _UIWindowSceneActivationInteractionPolicy = _UIWindowSceneActivationInteractionPolicy(rawValue: 0)!
  public static let _isPrivate: Bool = true
  public init() {}
}
public struct UITraitResolvesNaturalAlignmentWithBaseWritingDirection : UITraitDefinition {
  public static let defaultValue: Bool? = nil
  public init() {}
}

extension UIMutableTraits {
  public var _headroomUsage: _UIHDRHeadroomUsage {
    get { self[_UITraitHDRHeadroomUsage.self] }
    set { self[_UITraitHDRHeadroomUsage.self] = newValue }
  }
  public var navigationTitleAlignment: UINavigationItemTitleAlignment {
    get { self[UITraitNavigationTitleAlignment.self] }
    set { self[UITraitNavigationTitleAlignment.self] = newValue }
  }
  public var _glassContainerMorphTarget: UIView? {
    get { self[_UITraitGlassContainerMorphTarget.self] }
    set { self[_UITraitGlassContainerMorphTarget.self] = newValue }
  }
  public var systemPrefersReducedResourceUsage: Bool {
    get { self[UITraitSystemPrefersReducedResourceUsage.self] }
    set { self[UITraitSystemPrefersReducedResourceUsage.self] = newValue }
  }
}

extension UITraitCollection {
  public var systemPrefersReducedResourceUsage: Bool { self[UITraitSystemPrefersReducedResourceUsage.self] }
  public var _activationInteractionPolicy: _UIWindowSceneActivationInteractionPolicy { self[_UITraitWindowSceneActivationInteractionPolicy.self] }
  /// UIKit 27: copy-modify with a mutations closure (the wrapper only matters to SwiftUI's environment resolution).
  public func _modifyingTraits(environmentWrapper: NSObject?, mutations: (inout any UIMutableTraits) -> Void) -> UITraitCollection {
    return modifyingTraits(mutations)
  }
}

// iOS 27 gives UIPresentationController its own trait overrides (sheets set userInterfaceStyle etc. on them).
extension UIPresentationController {
  public var traitOverrides: UITraitOverrides {
    get { UITraitOverrides(storage: _encGetOrCreateStorage(for: self)) }
    set { _encSetStorage(newValue.storage, for: self) }
  }
}

// MARK: SwiftUI <-> UITraitCollection environment bridge
@available(iOS 13.0, macOS 10.15, *)
@_originallyDefinedIn(module: "SwiftUI", macOS 26.0, iOS 26.0)
public protocol UITraitBridgedEnvironmentKey : EnvironmentKey {
  static func read(from traitCollection: UITraitCollection) -> Self.Value
  static func write(to mutableTraits: inout any UIMutableTraits, value: Self.Value)
}

/// Hidden environment key: the trait collection the bridged values are read from / written into.
struct _EncoreInheritedTraitCollectionKey : EnvironmentKey {
  static var defaultValue: UITraitCollection? { nil }
}

extension EnvironmentValues {
  public var coreInheritedTraitCollection: UITraitCollection? {
    self[_EncoreInheritedTraitCollectionKey.self]
  }
  public func coreGetBridgedValue<K: UITraitBridgedEnvironmentKey>(for key: K.Type) -> K.Value {
    if let traits = coreInheritedTraitCollection { return K.read(from: traits) }
    return K.defaultValue
  }
  public mutating func coreSetBridgedValue<K: UITraitBridgedEnvironmentKey>(value: K.Value, for key: K.Type) {
    let base = coreInheritedTraitCollection ?? UITraitCollection()
    let updated = base._modifyingTraits(environmentWrapper: nil) { traits in K.write(to: &traits, value: value) }
    self[_EncoreInheritedTraitCollectionKey.self] = updated
  }
}

/// The platform hook SwiftUICore consults for environment keys that live in the UITraitCollection.
open class UICorePlatformBridgedEnvironmentKeyDefinition : PlatformBridgedEnvironmentKeyDefinition {
  open override class func read<K: EnvironmentKey>(for key: K.Type, from environment: EnvironmentValues) -> K.Value {
    if let bridged = K.self as? any UITraitBridgedEnvironmentKey.Type {
      return _encReadBridged(bridged, environment) as! K.Value
    }
    return environment[key]
  }
  open override class func write<K: EnvironmentKey>(for key: K.Type, to environment: inout EnvironmentValues, value: K.Value) {
    if let bridged = K.self as? any UITraitBridgedEnvironmentKey.Type {
      _encWriteBridged(bridged, &environment, value)
      return
    }
    environment[key] = value
  }
}
private func _encReadBridged<B: UITraitBridgedEnvironmentKey>(_ type: B.Type, _ environment: EnvironmentValues) -> Any {
  environment.coreGetBridgedValue(for: type)
}
private func _encWriteBridged<B: UITraitBridgedEnvironmentKey>(_ type: B.Type, _ environment: inout EnvironmentValues, _ value: Any) {
  if let v = value as? B.Value { environment.coreSetBridgedValue(value: v, for: type) }
}

// MARK: UITraitCollection -> SwiftUI environment resolution
// UIKit 27 maps every UITraitCollection trait onto EnvironmentValues. Here the resolved trait collection is stored in the
// hidden inherited-trait-collection key and all UITraitBridgedEnvironmentKey reads go through it (coreGetBridgedValue), so a
// single store backs colorScheme, dynamicTypeSize, size classes, layout direction and every other bridged key.
private func _encoreTypeSize(_ category: UIContentSizeCategory) -> DynamicTypeSize? {
  switch category.rawValue {   // UIContentSizeCategory's constants are these strings
  case "UICTContentSizeCategoryXS": return .xSmall
  case "UICTContentSizeCategoryS": return .small
  case "UICTContentSizeCategoryM": return .medium
  case "UICTContentSizeCategoryL": return .large
  case "UICTContentSizeCategoryXL": return .xLarge
  case "UICTContentSizeCategoryXXL": return .xxLarge
  case "UICTContentSizeCategoryXXXL": return .xxxLarge
  case "UICTContentSizeCategoryAccessibilityM": return .accessibility1
  case "UICTContentSizeCategoryAccessibilityL": return .accessibility2
  case "UICTContentSizeCategoryAccessibilityXL": return .accessibility3
  case "UICTContentSizeCategoryAccessibilityXXL": return .accessibility4
  case "UICTContentSizeCategoryAccessibilityXXXL": return .accessibility5
  default: return nil
  }
}

@frozen public struct UICoreTraitCollectionResolutionOptions : OptionSet {
  public let rawValue: Int
  public init(rawValue: Int) { self.rawValue = rawValue }
  public static var forColorsOnly: UICoreTraitCollectionResolutionOptions { UICoreTraitCollectionResolutionOptions(rawValue: 1 << 0) }
  public static var forImageAssetsOnly: UICoreTraitCollectionResolutionOptions { UICoreTraitCollectionResolutionOptions(rawValue: 1 << 1) }
}
extension UITraitCollection {
  public func coreResolvedBaseEnvironment(base: EnvironmentValues, traitEnvironment: UIView?) -> EnvironmentValues {
    var environment = base
    environment[_EncoreInheritedTraitCollectionKey.self] = self
    // UIKit's own values are not bridged keys: UIKit 27 writes each one into the environment here. Without this
    // SwiftUI reads its defaults (light, no size class, scale 1) whatever the view's traits say.
    switch userInterfaceStyle {
    case .light: environment.colorScheme = .light
    case .dark: environment.colorScheme = .dark
    default: break
    }
    switch accessibilityContrast {
    case .normal: environment._colorSchemeContrast = .standard
    case .high: environment._colorSchemeContrast = .increased
    default: break
    }
    switch layoutDirection {
    case .leftToRight: environment.layoutDirection = .leftToRight
    case .rightToLeft: environment.layoutDirection = .rightToLeft
    default: break
    }
    switch horizontalSizeClass {
    case .compact: environment.horizontalSizeClass = .compact
    case .regular: environment.horizontalSizeClass = .regular
    default: break
    }
    switch verticalSizeClass {
    case .compact: environment.verticalSizeClass = .compact
    case .regular: environment.verticalSizeClass = .regular
    default: break
    }
    switch legibilityWeight {
    case .regular: environment.legibilityWeight = .regular
    case .bold: environment.legibilityWeight = .bold
    default: break
    }
    if let size = _encoreTypeSize(preferredContentSizeCategory) { environment.dynamicTypeSize = size }
    if displayScale > 0 { environment.displayScale = displayScale }
    return environment
  }
  public func coreResolvedGlassMaterialEnvironment(base: EnvironmentValues) -> EnvironmentValues { base }
  public func coreResolvedTraitCollection(environment: EnvironmentValues, wrapper: ViewGraphHostEnvironmentWrapper?, options: UICoreTraitCollectionResolutionOptions) -> UITraitCollection {
    let traits = _encoreStyledTraits(environment)
    // The wrapper is how environment objects and custom keys reach a hosting view nested in a platform view.
    guard let wrapper = wrapper else { return traits }
    return UITraitCollection(traitsFrom: [traits, UITraitCollection._traitCollection(withEnvironmentWrapper: wrapper)])
  }
  private func _encoreStyledTraits(_ environment: EnvironmentValues) -> UITraitCollection {
    guard let traits = environment.coreInheritedTraitCollection else { return self }
    // `.environment(\.colorScheme, _)` overrides must reach UIKit views and dynamic colours.
    let style: UIUserInterfaceStyle = environment.colorScheme == .dark ? .dark : .light
    if traits.userInterfaceStyle == .unspecified || traits.userInterfaceStyle == style { return traits }
    return traits.modifyingTraits { $0.userInterfaceStyle = style }
  }
}

// For UICorePlatformViewHost (Host_PlatformHost.swift), which is compiled separately.
@_silgen_name("encoreResolvedTraits")
public func _encoreResolvedTraits(_ base: UITraitCollection, _ environment: EnvironmentValues, _ wrapper: ViewGraphHostEnvironmentWrapper) -> UITraitCollection {
  base.coreResolvedTraitCollection(environment: environment, wrapper: wrapper, options: UICoreTraitCollectionResolutionOptions(rawValue: 0))
}

// Only what SwiftUI decides; size classes and the rest keep coming from the parent controller.
@_silgen_name("encoreChildOverride")
public func _encoreChildOverride(_ environment: EnvironmentValues, _ wrapper: ViewGraphHostEnvironmentWrapper) -> UITraitCollection {
  UITraitCollection(traitsFrom: [UITraitCollection(userInterfaceStyle: environment.colorScheme == .dark ? .dark : .light),
                                 UITraitCollection._traitCollection(withEnvironmentWrapper: wrapper)])
}
