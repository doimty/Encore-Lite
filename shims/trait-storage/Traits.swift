// UIKit 16 trait storage. Use the imported Objective-C ownership rules.
// objc_getAssociatedObject returns a borrowed reference. Describing it as
// a Swift function returning an owned object releases storage too early.
import Foundation
import ObjectiveC

private let _encTraitStorageKey = UnsafeMutablePointer<UInt8>.allocate(capacity: 1)

final class _EncoreTraitOverridesStorage {
  var values: [ObjectIdentifier: Any] = [:]
  init() {}
}

private func _encStorage(for object: AnyObject) -> _EncoreTraitOverridesStorage? {
  return objc_getAssociatedObject(object, UnsafeRawPointer(_encTraitStorageKey)) as? _EncoreTraitOverridesStorage
}
func _encGetOrCreateStorage(for object: AnyObject) -> _EncoreTraitOverridesStorage {
  if let s = _encStorage(for: object) { return s }
  let s = _EncoreTraitOverridesStorage()
  objc_setAssociatedObject(object, UnsafeRawPointer(_encTraitStorageKey), s, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
  return s
}
func _encSetStorage(_ storage: _EncoreTraitOverridesStorage, for object: AnyObject) {
  objc_setAssociatedObject(object, UnsafeRawPointer(_encTraitStorageKey), storage, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
}

public protocol UITraitDefinition {
  associatedtype Value
  static var defaultValue: Self.Value { get }
  static var identifier: String { get }
  static var name: String { get }
  static var affectsColorAppearance: Bool { get }
  static var _defaultValueRepresentsUnspecified: Bool { get }
  static var _isPrivate: Bool { get }
}
extension UITraitDefinition {
  public static var identifier: String { return String(reflecting: Self.self) }
  public static var name: String { return identifier }
  public static var affectsColorAppearance: Bool { return false }
  public static var _defaultValueRepresentsUnspecified: Bool { return false }
  public static var _isPrivate: Bool { return false }
}
public typealias UITrait = any UITraitDefinition.Type

public protocol _UICustomRawRepresentableTraitDefinition : UITraitDefinition {
  associatedtype _CustomRawValue
  static func _customRawValue(for value: Self.Value) -> Self._CustomRawValue
  static func _value(from customRawValue: Self._CustomRawValue) -> Self.Value?
}

public protocol UIMutableTraits {
  subscript<T>(trait: T.Type) -> T.Value where T : UITraitDefinition { get set }
  subscript<T>(trait: T.Type) -> T.Value where T : UITraitDefinition, T.Value == CGFloat { get set }
  subscript<T>(trait: T.Type) -> T.Value where T : UITraitDefinition, T.Value == CGFloat? { get set }
  subscript<T>(trait: T.Type) -> T.Value where T : UITraitDefinition, T.Value == Double { get set }
  subscript<T>(trait: T.Type) -> T.Value where T : UITraitDefinition, T.Value == Double? { get set }
  subscript<T>(trait: T.Type) -> T.Value where T : UITraitDefinition, T.Value == Int { get set }
  subscript<T>(trait: T.Type) -> T.Value where T : UITraitDefinition, T.Value == Int? { get set }
  subscript<T>(trait: T.Type) -> T.Value where T : UITraitDefinition, T.Value == Bool { get set }
  subscript<T>(trait: T.Type) -> T.Value where T : _UICustomRawRepresentableTraitDefinition { get set }
  subscript<T>(trait: T.Type) -> T.Value where T : _UICustomRawRepresentableTraitDefinition, T._CustomRawValue == CGFloat { get set }
  subscript<T>(trait: T.Type) -> T.Value where T : _UICustomRawRepresentableTraitDefinition, T._CustomRawValue == Double { get set }
  subscript<T>(trait: T.Type) -> T.Value where T : _UICustomRawRepresentableTraitDefinition, T._CustomRawValue == Int { get set }
  subscript<T>(trait: T.Type) -> T.Value where T : UITraitDefinition, T.Value : RawRepresentable { get set }
  subscript<T>(trait: T.Type) -> T.Value where T : UITraitDefinition, T.Value : RawRepresentable, T.Value.RawValue == CGFloat { get set }
  subscript<T>(trait: T.Type) -> T.Value where T : UITraitDefinition, T.Value : RawRepresentable, T.Value.RawValue == Double { get set }
  subscript<T>(trait: T.Type) -> T.Value where T : UITraitDefinition, T.Value : RawRepresentable, T.Value.RawValue == Int { get set }
}

public struct UITraitUserInterfaceIdiom : UITraitDefinition {
  public static let defaultValue: UIUserInterfaceIdiom = .unspecified
  public init() {}
}
public struct UITraitUserInterfaceStyle : UITraitDefinition {
  public static let defaultValue: UIUserInterfaceStyle = .unspecified
  public static let affectsColorAppearance: Bool = true
  public init() {}
}
public struct UITraitLayoutDirection : UITraitDefinition {
  public static let defaultValue: UITraitEnvironmentLayoutDirection = .unspecified
  public init() {}
}
public struct UITraitDisplayScale : UITraitDefinition {
  public static let defaultValue: CGFloat = 0
  public init() {}
}
public struct UITraitHorizontalSizeClass : UITraitDefinition {
  public static let defaultValue: UIUserInterfaceSizeClass = .unspecified
  public init() {}
}
public struct UITraitVerticalSizeClass : UITraitDefinition {
  public static let defaultValue: UIUserInterfaceSizeClass = .unspecified
  public init() {}
}
public struct UITraitForceTouchCapability : UITraitDefinition {
  public static let defaultValue: UIForceTouchCapability = .unknown
  public init() {}
}
public struct UITraitPreferredContentSizeCategory : UITraitDefinition {
  public static let defaultValue: UIContentSizeCategory = .unspecified
  public init() {}
}
public struct UITraitDisplayGamut : UITraitDefinition {
  public static let defaultValue: UIDisplayGamut = .unspecified
  public init() {}
}
public struct UITraitAccessibilityContrast : UITraitDefinition {
  public static let defaultValue: UIAccessibilityContrast = .unspecified
  public static let affectsColorAppearance: Bool = true
  public init() {}
}
public struct UITraitUserInterfaceLevel : UITraitDefinition {
  public static let defaultValue: UIUserInterfaceLevel = .unspecified
  public static let affectsColorAppearance: Bool = true
  public init() {}
}
public struct UITraitLegibilityWeight : UITraitDefinition {
  public static let defaultValue: UILegibilityWeight = .unspecified
  public init() {}
}
public struct UITraitActiveAppearance : UITraitDefinition {
  public static let defaultValue: UIUserInterfaceActiveAppearance = .unspecified
  public init() {}
}
public struct UITraitToolbarItemPresentationSize : UITraitDefinition {
  public static let defaultValue: UINSToolbarItemPresentationSize = .unspecified
  public init() {}
}
public struct UITraitImageDynamicRange : UITraitDefinition {
  public static let defaultValue: UIImageDynamicRange = .unspecified
  public init() {}
}
public struct UITraitTypesettingLanguage : UITraitDefinition {
  public static let defaultValue: Locale.Language? = nil
  public init() {}
}

public struct UITraitOverrides : UIMutableTraits {
  var storage: _EncoreTraitOverridesStorage
  init(storage: _EncoreTraitOverridesStorage) { self.storage = storage }
  public init() { self.storage = _EncoreTraitOverridesStorage() }

  public func contains(_ trait: UITrait) -> Bool {
    return storage.values[ObjectIdentifier(trait)] != nil
  }
  public mutating func remove(_ trait: UITrait) {
    storage.values.removeValue(forKey: ObjectIdentifier(trait))
  }
  public subscript<T>(trait: T.Type) -> T.Value where T : UITraitDefinition {
    get { _encReadOverride(T.self, storage: storage) }
    set { _encWriteOverride(trait, value: newValue, storage: storage) }
  }
  public subscript<T>(trait: T.Type) -> T.Value where T : UITraitDefinition, T.Value == CGFloat {
    get { _encReadOverride(T.self, storage: storage) }
    set { _encWriteOverride(trait, value: newValue, storage: storage) }
  }
  public subscript<T>(trait: T.Type) -> T.Value where T : UITraitDefinition, T.Value == CGFloat? {
    get { _encReadOverride(T.self, storage: storage) }
    set { _encWriteOverride(trait, value: newValue, storage: storage) }
  }
  public subscript<T>(trait: T.Type) -> T.Value where T : UITraitDefinition, T.Value == Double {
    get { _encReadOverride(T.self, storage: storage) }
    set { _encWriteOverride(trait, value: newValue, storage: storage) }
  }
  public subscript<T>(trait: T.Type) -> T.Value where T : UITraitDefinition, T.Value == Double? {
    get { _encReadOverride(T.self, storage: storage) }
    set { _encWriteOverride(trait, value: newValue, storage: storage) }
  }
  public subscript<T>(trait: T.Type) -> T.Value where T : UITraitDefinition, T.Value == Int {
    get { _encReadOverride(T.self, storage: storage) }
    set { _encWriteOverride(trait, value: newValue, storage: storage) }
  }
  public subscript<T>(trait: T.Type) -> T.Value where T : UITraitDefinition, T.Value == Int? {
    get { _encReadOverride(T.self, storage: storage) }
    set { _encWriteOverride(trait, value: newValue, storage: storage) }
  }
  public subscript<T>(trait: T.Type) -> T.Value where T : UITraitDefinition, T.Value == Bool {
    get { _encReadOverride(T.self, storage: storage) }
    set { _encWriteOverride(trait, value: newValue, storage: storage) }
  }
  public subscript<T>(trait: T.Type) -> T.Value where T : _UICustomRawRepresentableTraitDefinition {
    get { _encReadOverride(T.self, storage: storage) }
    set { _encWriteOverride(trait, value: newValue, storage: storage) }
  }
  public subscript<T>(trait: T.Type) -> T.Value where T : _UICustomRawRepresentableTraitDefinition, T._CustomRawValue == CGFloat {
    get { _encReadOverride(T.self, storage: storage) }
    set { _encWriteOverride(trait, value: newValue, storage: storage) }
  }
  public subscript<T>(trait: T.Type) -> T.Value where T : _UICustomRawRepresentableTraitDefinition, T._CustomRawValue == Double {
    get { _encReadOverride(T.self, storage: storage) }
    set { _encWriteOverride(trait, value: newValue, storage: storage) }
  }
  public subscript<T>(trait: T.Type) -> T.Value where T : _UICustomRawRepresentableTraitDefinition, T._CustomRawValue == Int {
    get { _encReadOverride(T.self, storage: storage) }
    set { _encWriteOverride(trait, value: newValue, storage: storage) }
  }
  public subscript<T>(trait: T.Type) -> T.Value where T : UITraitDefinition, T.Value : RawRepresentable {
    get { _encReadOverride(T.self, storage: storage) }
    set { _encWriteOverride(trait, value: newValue, storage: storage) }
  }
  public subscript<T>(trait: T.Type) -> T.Value where T : UITraitDefinition, T.Value : RawRepresentable, T.Value.RawValue == CGFloat {
    get { _encReadOverride(T.self, storage: storage) }
    set { _encWriteOverride(trait, value: newValue, storage: storage) }
  }
  public subscript<T>(trait: T.Type) -> T.Value where T : UITraitDefinition, T.Value : RawRepresentable, T.Value.RawValue == Double {
    get { _encReadOverride(T.self, storage: storage) }
    set { _encWriteOverride(trait, value: newValue, storage: storage) }
  }
  public subscript<T>(trait: T.Type) -> T.Value where T : UITraitDefinition, T.Value : RawRepresentable, T.Value.RawValue == Int {
    get { _encReadOverride(T.self, storage: storage) }
    set { _encWriteOverride(trait, value: newValue, storage: storage) }
  }
}

private func _encReadOverride<T: UITraitDefinition>(_ trait: T.Type, storage: _EncoreTraitOverridesStorage) -> T.Value {
  if let box = storage.values[ObjectIdentifier(trait)] {
    return box as! T.Value
  }
  return T.defaultValue
}
private func _encWriteOverride<T: UITraitDefinition>(_ trait: T.Type, value: T.Value, storage: _EncoreTraitOverridesStorage) {
  storage.values[ObjectIdentifier(trait)] = value
}

extension UIMutableTraits {
  public var userInterfaceIdiom: UIUserInterfaceIdiom {
    get { self[UITraitUserInterfaceIdiom.self] }
    set { self[UITraitUserInterfaceIdiom.self] = newValue }
  }
  public var userInterfaceStyle: UIUserInterfaceStyle {
    get { self[UITraitUserInterfaceStyle.self] }
    set { self[UITraitUserInterfaceStyle.self] = newValue }
  }
  public var layoutDirection: UITraitEnvironmentLayoutDirection {
    get { self[UITraitLayoutDirection.self] }
    set { self[UITraitLayoutDirection.self] = newValue }
  }
  public var displayScale: CGFloat {
    get { self[UITraitDisplayScale.self] }
    set { self[UITraitDisplayScale.self] = newValue }
  }
  public var horizontalSizeClass: UIUserInterfaceSizeClass {
    get { self[UITraitHorizontalSizeClass.self] }
    set { self[UITraitHorizontalSizeClass.self] = newValue }
  }
  public var verticalSizeClass: UIUserInterfaceSizeClass {
    get { self[UITraitVerticalSizeClass.self] }
    set { self[UITraitVerticalSizeClass.self] = newValue }
  }
  public var forceTouchCapability: UIForceTouchCapability {
    get { self[UITraitForceTouchCapability.self] }
    set { self[UITraitForceTouchCapability.self] = newValue }
  }
  public var preferredContentSizeCategory: UIContentSizeCategory {
    get { self[UITraitPreferredContentSizeCategory.self] }
    set { self[UITraitPreferredContentSizeCategory.self] = newValue }
  }
  public var displayGamut: UIDisplayGamut {
    get { self[UITraitDisplayGamut.self] }
    set { self[UITraitDisplayGamut.self] = newValue }
  }
  public var accessibilityContrast: UIAccessibilityContrast {
    get { self[UITraitAccessibilityContrast.self] }
    set { self[UITraitAccessibilityContrast.self] = newValue }
  }
  public var userInterfaceLevel: UIUserInterfaceLevel {
    get { self[UITraitUserInterfaceLevel.self] }
    set { self[UITraitUserInterfaceLevel.self] = newValue }
  }
  public var legibilityWeight: UILegibilityWeight {
    get { self[UITraitLegibilityWeight.self] }
    set { self[UITraitLegibilityWeight.self] = newValue }
  }
  public var activeAppearance: UIUserInterfaceActiveAppearance {
    get { self[UITraitActiveAppearance.self] }
    set { self[UITraitActiveAppearance.self] = newValue }
  }
  public var toolbarItemPresentationSize: UINSToolbarItemPresentationSize {
    get { self[UITraitToolbarItemPresentationSize.self] }
    set { self[UITraitToolbarItemPresentationSize.self] = newValue }
  }
  public var imageDynamicRange: UIImageDynamicRange {
    get { self[UITraitImageDynamicRange.self] }
    set { self[UITraitImageDynamicRange.self] = newValue }
  }
  public var typesettingLanguage: Locale.Language? {
    get { self[UITraitTypesettingLanguage.self] }
    set { self[UITraitTypesettingLanguage.self] = newValue }
  }
}

private func _encNativeRead<T: UITraitDefinition>(_ tc: UITraitCollection, _ trait: T.Type) -> T.Value? {
  let type = ObjectIdentifier(T.self)
  if type == ObjectIdentifier(UITraitUserInterfaceIdiom.self) {
    return tc.userInterfaceIdiom as? T.Value
  }
  if type == ObjectIdentifier(UITraitUserInterfaceStyle.self) {
    return tc.userInterfaceStyle as? T.Value
  }
  if type == ObjectIdentifier(UITraitLayoutDirection.self) {
    return tc.layoutDirection as? T.Value
  }
  if type == ObjectIdentifier(UITraitDisplayScale.self) {
    return tc.displayScale as? T.Value
  }
  if type == ObjectIdentifier(UITraitHorizontalSizeClass.self) {
    return tc.horizontalSizeClass as? T.Value
  }
  if type == ObjectIdentifier(UITraitVerticalSizeClass.self) {
    return tc.verticalSizeClass as? T.Value
  }
  if type == ObjectIdentifier(UITraitForceTouchCapability.self) {
    return tc.forceTouchCapability as? T.Value
  }
  if type == ObjectIdentifier(UITraitPreferredContentSizeCategory.self) {
    return tc.preferredContentSizeCategory as? T.Value
  }
  if type == ObjectIdentifier(UITraitDisplayGamut.self) {
    return tc.displayGamut as? T.Value
  }
  if type == ObjectIdentifier(UITraitAccessibilityContrast.self) {
    return tc.accessibilityContrast as? T.Value
  }
  if type == ObjectIdentifier(UITraitUserInterfaceLevel.self) {
    return tc.userInterfaceLevel as? T.Value
  }
  if type == ObjectIdentifier(UITraitLegibilityWeight.self) {
    return tc.legibilityWeight as? T.Value
  }
  if type == ObjectIdentifier(UITraitActiveAppearance.self) {
    return tc.activeAppearance as? T.Value
  }
  return nil
}

private func _encTraitValue<T: UITraitDefinition>(_ tc: UITraitCollection, _ trait: T.Type) -> T.Value {
  if let storage = _encStorage(for: tc), let box = storage.values[ObjectIdentifier(trait)] {
    return box as! T.Value
  }
  if let v = _encNativeRead(tc, trait) { return v }
  return T.defaultValue
}

private func _encMakeCollections(from storage: _EncoreTraitOverridesStorage) -> (collections: [UITraitCollection], remaining: [ObjectIdentifier: Any]) {
  var result: [UITraitCollection] = []
  var remaining: [ObjectIdentifier: Any] = [:]
  for (key, box) in storage.values {
    if key == ObjectIdentifier(UITraitUserInterfaceIdiom.self), let v = box as? UIUserInterfaceIdiom {
      result.append(UITraitCollection(userInterfaceIdiom: v))
    } else if key == ObjectIdentifier(UITraitUserInterfaceStyle.self), let v = box as? UIUserInterfaceStyle {
      result.append(UITraitCollection(userInterfaceStyle: v))
    } else if key == ObjectIdentifier(UITraitLayoutDirection.self), let v = box as? UITraitEnvironmentLayoutDirection {
      result.append(UITraitCollection(layoutDirection: v))
    } else if key == ObjectIdentifier(UITraitDisplayScale.self), let v = box as? CGFloat {
      result.append(UITraitCollection(displayScale: v))
    } else if key == ObjectIdentifier(UITraitHorizontalSizeClass.self), let v = box as? UIUserInterfaceSizeClass {
      result.append(UITraitCollection(horizontalSizeClass: v))
    } else if key == ObjectIdentifier(UITraitVerticalSizeClass.self), let v = box as? UIUserInterfaceSizeClass {
      result.append(UITraitCollection(verticalSizeClass: v))
    } else if key == ObjectIdentifier(UITraitForceTouchCapability.self), let v = box as? UIForceTouchCapability {
      result.append(UITraitCollection(forceTouchCapability: v))
    } else if key == ObjectIdentifier(UITraitPreferredContentSizeCategory.self), let v = box as? UIContentSizeCategory {
      result.append(UITraitCollection(preferredContentSizeCategory: v))
    } else if key == ObjectIdentifier(UITraitDisplayGamut.self), let v = box as? UIDisplayGamut {
      result.append(UITraitCollection(displayGamut: v))
    } else if key == ObjectIdentifier(UITraitAccessibilityContrast.self), let v = box as? UIAccessibilityContrast {
      result.append(UITraitCollection(accessibilityContrast: v))
    } else if key == ObjectIdentifier(UITraitUserInterfaceLevel.self), let v = box as? UIUserInterfaceLevel {
      result.append(UITraitCollection(userInterfaceLevel: v))
    } else if key == ObjectIdentifier(UITraitLegibilityWeight.self), let v = box as? UILegibilityWeight {
      result.append(UITraitCollection(legibilityWeight: v))
    } else if key == ObjectIdentifier(UITraitActiveAppearance.self), let v = box as? UIUserInterfaceActiveAppearance {
      result.append(UITraitCollection(activeAppearance: v))
    } else {
      remaining[key] = box
    }
  }
  return (result, remaining)
}

extension UITraitCollection {
  public typealias TraitMutations = (_ mutableTraits: inout any UIMutableTraits) -> Void

  public convenience init(mutations body: TraitMutations) {
    let storage = _EncoreTraitOverridesStorage()
    var traits: any UIMutableTraits = UITraitOverrides(storage: storage)
    body(&traits)
    let made = _encMakeCollections(from: storage)
    let base = UITraitCollection()
    let all = made.collections
    if all.isEmpty {
      self.init(traitsFrom: [base])
    } else {
      self.init(traitsFrom: all)
    }
    if !made.remaining.isEmpty {
      let s = _EncoreTraitOverridesStorage()
      s.values = made.remaining
      _encSetStorage(s, for: self)
    }
  }

  public func modifyingTraits(_ body: TraitMutations) -> UITraitCollection {
    let storage = _EncoreTraitOverridesStorage()
    var traits: any UIMutableTraits = UITraitOverrides(storage: storage)
    body(&traits)
    let made = _encMakeCollections(from: storage)
    if made.collections.isEmpty && made.remaining.isEmpty {
      return self
    }
    let result = UITraitCollection(traitsFrom: [self] + made.collections)
    let s = _EncoreTraitOverridesStorage()
    s.values = storage.values
    _encSetStorage(s, for: result)
    return result
  }

  public static var systemTraitsAffectingColorAppearance: [UITrait] {
    return [UITraitUserInterfaceStyle.self, UITraitAccessibilityContrast.self, UITraitUserInterfaceLevel.self]
  }

  public var typesettingLanguage: Locale.Language? {
    if let storage = _encStorage(for: self) {
      if let box = storage.values[ObjectIdentifier(UITraitTypesettingLanguage.self)] {
        if let lang = box as? Locale.Language { return lang }
      }
    }
    return nil
  }
  public subscript<T>(trait: T.Type) -> T.Value where T : UITraitDefinition {
    get { _encTraitValue(self, T.self) }
  }
  public subscript<T>(trait: T.Type) -> T.Value where T : UITraitDefinition, T.Value == CGFloat {
    get { _encTraitValue(self, T.self) }
  }
  public subscript<T>(trait: T.Type) -> T.Value where T : UITraitDefinition, T.Value == CGFloat? {
    get { _encTraitValue(self, T.self) }
  }
  public subscript<T>(trait: T.Type) -> T.Value where T : UITraitDefinition, T.Value == Double {
    get { _encTraitValue(self, T.self) }
  }
  public subscript<T>(trait: T.Type) -> T.Value where T : UITraitDefinition, T.Value == Double? {
    get { _encTraitValue(self, T.self) }
  }
  public subscript<T>(trait: T.Type) -> T.Value where T : UITraitDefinition, T.Value == Int {
    get { _encTraitValue(self, T.self) }
  }
  public subscript<T>(trait: T.Type) -> T.Value where T : UITraitDefinition, T.Value == Int? {
    get { _encTraitValue(self, T.self) }
  }
  public subscript<T>(trait: T.Type) -> T.Value where T : UITraitDefinition, T.Value == Bool {
    get { _encTraitValue(self, T.self) }
  }
  public subscript<T>(trait: T.Type) -> T.Value where T : _UICustomRawRepresentableTraitDefinition {
    get { _encTraitValue(self, T.self) }
  }
  public subscript<T>(trait: T.Type) -> T.Value where T : _UICustomRawRepresentableTraitDefinition, T._CustomRawValue == CGFloat {
    get { _encTraitValue(self, T.self) }
  }
  public subscript<T>(trait: T.Type) -> T.Value where T : _UICustomRawRepresentableTraitDefinition, T._CustomRawValue == Double {
    get { _encTraitValue(self, T.self) }
  }
  public subscript<T>(trait: T.Type) -> T.Value where T : _UICustomRawRepresentableTraitDefinition, T._CustomRawValue == Int {
    get { _encTraitValue(self, T.self) }
  }
  public subscript<T>(trait: T.Type) -> T.Value where T : UITraitDefinition, T.Value : RawRepresentable {
    get { _encTraitValue(self, T.self) }
  }
  public subscript<T>(trait: T.Type) -> T.Value where T : UITraitDefinition, T.Value : RawRepresentable, T.Value.RawValue == CGFloat {
    get { _encTraitValue(self, T.self) }
  }
  public subscript<T>(trait: T.Type) -> T.Value where T : UITraitDefinition, T.Value : RawRepresentable, T.Value.RawValue == Double {
    get { _encTraitValue(self, T.self) }
  }
  public subscript<T>(trait: T.Type) -> T.Value where T : UITraitDefinition, T.Value : RawRepresentable, T.Value.RawValue == Int {
    get { _encTraitValue(self, T.self) }
  }
}

extension UIWindowScene {
  public var traitOverrides: UITraitOverrides {
    get { UITraitOverrides(storage: _encGetOrCreateStorage(for: self)) }
    set { _encSetStorage(newValue.storage, for: self) }
  }
}
extension UIView {
  public var traitOverrides: UITraitOverrides {
    get { UITraitOverrides(storage: _encGetOrCreateStorage(for: self)) }
    set { _encSetStorage(newValue.storage, for: self) }
  }
}
extension UIViewController {
  public var traitOverrides: UITraitOverrides {
    get { UITraitOverrides(storage: _encGetOrCreateStorage(for: self)) }
    set { _encSetStorage(newValue.storage, for: self) }
  }
}

// Compare native values directly. The imported Objective-C enum boxes do
// not all provide an AnyHashable conformance on iOS 16.
private func traitChanged(_ type: UITrait, from old: UITraitCollection, to new: UITraitCollection) -> Bool {
    let key = ObjectIdentifier(type)
    if key == ObjectIdentifier(UITraitUserInterfaceStyle.self) { return old.userInterfaceStyle != new.userInterfaceStyle }
    if key == ObjectIdentifier(UITraitHorizontalSizeClass.self) { return old.horizontalSizeClass != new.horizontalSizeClass }
    if key == ObjectIdentifier(UITraitVerticalSizeClass.self) { return old.verticalSizeClass != new.verticalSizeClass }
    if key == ObjectIdentifier(UITraitPreferredContentSizeCategory.self) { return old.preferredContentSizeCategory != new.preferredContentSizeCategory }
    if key == ObjectIdentifier(UITraitDisplayScale.self) { return old.displayScale != new.displayScale }
    if key == ObjectIdentifier(UITraitDisplayGamut.self) { return old.displayGamut != new.displayGamut }
    if key == ObjectIdentifier(UITraitLayoutDirection.self) { return old.layoutDirection != new.layoutDirection }
    if key == ObjectIdentifier(UITraitAccessibilityContrast.self) { return old.accessibilityContrast != new.accessibilityContrast }
    if key == ObjectIdentifier(UITraitLegibilityWeight.self) { return old.legibilityWeight != new.legibilityWeight }
    if key == ObjectIdentifier(UITraitUserInterfaceLevel.self) { return old.userInterfaceLevel != new.userInterfaceLevel }
    if key == ObjectIdentifier(UITraitForceTouchCapability.self) { return old.forceTouchCapability != new.forceTouchCapability }
    if key == ObjectIdentifier(UITraitUserInterfaceIdiom.self) { return old.userInterfaceIdiom != new.userInterfaceIdiom }
    if key == ObjectIdentifier(UITraitActiveAppearance.self) { return old.activeAppearance != new.activeAppearance }
    return false
}

private func observeNativeTraits<Environment: UITraitEnvironment>(
    _ owner: any UITraitEnvironment, _ traits: [UITrait],
    _ handler: @escaping (Environment, UITraitCollection) -> Void
) -> NSObject {
    encoreObserveTraits(owner) { [weak owner] old, new in
        guard let environment = owner as? Environment else { return }
        for type in traits where traitChanged(type, from: old, to: new) {
            handler(environment, old)
            return
        }
    }
}

extension UIView {
    @_silgen_name("$sSo6UIViewC5UIKitE23registerForTraitChanges_7handlerSo25UITraitChangeRegistration_pSayAC0H10Definition_pXpG_yx_So0H10CollectionCtctSo0H11EnvironmentRzlF")
    public func registerTraits<T: UITraitEnvironment>(_ traits: [UITrait], handler: @escaping (T, UITraitCollection) -> Void) -> NSObject {
        observeNativeTraits(self, traits, handler)
    }
    @_silgen_name("$sSo6UIViewC5UIKitE25unregisterForTraitChangesyySo25UITraitChangeRegistration_pF")
    public func unregisterTraits(_ token: NSObject) { encoreStopObservingTraits(token) }
}

extension UIViewController {
    @_silgen_name("$sSo16UIViewControllerC5UIKitE23registerForTraitChanges_7handlerSo25UITraitChangeRegistration_pSayAC0I10Definition_pXpG_yx_So0I10CollectionCtctSo0I11EnvironmentRzlF")
    public func registerTraits<T: UITraitEnvironment>(_ traits: [UITrait], handler: @escaping (T, UITraitCollection) -> Void) -> NSObject {
        observeNativeTraits(self, traits, handler)
    }
    @_silgen_name("$sSo16UIViewControllerC5UIKitE25unregisterForTraitChangesyySo25UITraitChangeRegistration_pF")
    public func unregisterTraits(_ token: NSObject) { encoreStopObservingTraits(token) }
}

// Selector-based registration: UIKit sends the action to the registering
// object with zero, one (the environment) or two (environment, previous
// traits) arguments, matching the selector's arity.
private func sendTraitAction(_ target: NSObject, _ action: Selector, _ previous: UITraitCollection) {
    guard target.responds(to: action) else { return }
    let arity = NSStringFromSelector(action).filter { $0 == ":" }.count
    switch arity {
    case 0: _ = target.perform(action)
    case 1: _ = target.perform(action, with: target)
    default: _ = target.perform(action, with: target, with: previous)
    }
}

extension UIView {
    @_silgen_name("$sSo6UIViewC5UIKitE23registerForTraitChanges_6actionSo25UITraitChangeRegistration_pSayAC0H10Definition_pXpG_10ObjectiveC8SelectorVtF")
    public func registerTraits(_ traits: [UITrait], action: Selector) -> NSObject {
        observeNativeTraits(self, traits) { (view: UIView, previous: UITraitCollection) in
            sendTraitAction(view, action, previous)
        }
    }
}

extension UIViewController {
    @_silgen_name("$sSo16UIViewControllerC5UIKitE23registerForTraitChanges_6actionSo25UITraitChangeRegistration_pSayAC0I10Definition_pXpG_10ObjectiveC8SelectorVtF")
    public func registerTraits(_ traits: [UITrait], action: Selector) -> NSObject {
        observeNativeTraits(self, traits) { (controller: UIViewController, previous: UITraitCollection) in
            sendTraitAction(controller, action, previous)
        }
    }
}

extension UIWindowScene {
    @_silgen_name("$sSo13UIWindowSceneC5UIKitE23registerForTraitChanges_7handlerSo25UITraitChangeRegistration_pSayAC0I10Definition_pXpG_yx_So0I10CollectionCtctSo0I11EnvironmentRzlF")
    public func registerTraits<T: UITraitEnvironment>(_ traits: [UITrait], handler: @escaping (T, UITraitCollection) -> Void) -> NSObject {
        observeNativeTraits(self, traits, handler)
    }
    @_silgen_name("$sSo13UIWindowSceneC5UIKitE25unregisterForTraitChangesyySo25UITraitChangeRegistration_pF")
    public func unregisterTraits(_ token: NSObject) { encoreStopObservingTraits(token) }
}

extension UIPresentationController {
    @_silgen_name("$sSo24UIPresentationControllerC5UIKitE23registerForTraitChanges_7handlerSo25UITraitChangeRegistration_pSayAC0I10Definition_pXpG_yx_So0I10CollectionCtctSo0I11EnvironmentRzlF")
    public func registerTraits<T: UITraitEnvironment>(_ traits: [UITrait], handler: @escaping (T, UITraitCollection) -> Void) -> NSObject {
        observeNativeTraits(self, traits, handler)
    }
    @_silgen_name("$sSo24UIPresentationControllerC5UIKitE25unregisterForTraitChangesyySo25UITraitChangeRegistration_pF")
    public func unregisterTraits(_ token: NSObject) { encoreStopObservingTraits(token) }
}
