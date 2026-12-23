// Type-checking stand-in for the parts of shims/trait-storage/Traits.swift that UIKitSwift.swift uses. Never
// linked: the declarations compile to the same mangled names, which the trait-storage object provides.
import Foundation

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
    public static var identifier: String { fatalError() }
    public static var name: String { fatalError() }
    public static var affectsColorAppearance: Bool { fatalError() }
    public static var _defaultValueRepresentsUnspecified: Bool { fatalError() }
    public static var _isPrivate: Bool { fatalError() }
}
public struct UITraitUserInterfaceStyle: UITraitDefinition {
    public static let defaultValue: UIUserInterfaceStyle = .unspecified
}
public struct UITraitHorizontalSizeClass: UITraitDefinition {
    public static let defaultValue: UIUserInterfaceSizeClass = .unspecified
}
public struct UITraitVerticalSizeClass: UITraitDefinition {
    public static let defaultValue: UIUserInterfaceSizeClass = .unspecified
}
public struct UITraitOverrides {
    var storage: AnyObject
    public init() { fatalError() }
    public func contains(_ trait: any UITraitDefinition.Type) -> Bool { fatalError() }
    public subscript<T>(trait: T.Type) -> T.Value where T: UITraitDefinition {
        get { fatalError() }
        set { fatalError() }
    }
}
