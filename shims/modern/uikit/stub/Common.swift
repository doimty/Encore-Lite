// Stand-ins for SwiftUI/SwiftUICore declarations that appear in UIKit 27 signatures (Host slice).
// Built as module SwiftUICore with `-module-abi-name SwiftUI` so every type mangles exactly like the real
// SwiftUI.X (`7SwiftUI...`). Never linked: bodies are placeholders, only declarations, requirement order and
// @frozen-ness matter (they decide mangled names, call conventions and witness-table layout).
// Protocol requirement order below is the order of the real method descriptors in SwiftUICore (iOS 27).
import Foundation
import CoreGraphics
import QuartzCore

// MARK: value types
@frozen public struct EdgeInsets { public var top: CGFloat; public var leading: CGFloat; public var bottom: CGFloat; public var trailing: CGFloat
  public init(top: CGFloat, leading: CGFloat, bottom: CGFloat, trailing: CGFloat) { self.top = top; self.leading = leading; self.bottom = bottom; self.trailing = trailing }
  public init() { top = 0; leading = 0; bottom = 0; trailing = 0 } }
@frozen public struct SafeAreaRegions { public let rawValue: Int; public init(rawValue: Int) { self.rawValue = rawValue } }
public struct RectangleCornerInsets { public init(topLeft: CGFloat, topRight: CGFloat, bottomRight: CGFloat, bottomLeft: CGFloat) {} }
@frozen public struct RectangleCornerRadii { var a, b, c, d: CGFloat; public init(topLeft: CGFloat, topRight: CGFloat, bottomRight: CGFloat, bottomLeft: CGFloat) { a = topLeft; b = topRight; c = bottomRight; d = bottomLeft } }
public struct Time { public static var zero: Time { fatalError() }; public static var infinity: Time { fatalError() }; public init(seconds: Double) {} }
@frozen public struct _UpdateFidelity: Equatable { var raw: Int; public static var milliseconds: _UpdateFidelity { fatalError() } }
@frozen public struct ProposedViewSize {
  public var width: CGFloat?
  public var height: CGFloat?
  public init(width: CGFloat?, height: CGFloat?) { self.width = width; self.height = height }
  public static var unspecified: ProposedViewSize { fatalError() }
}
@frozen public struct VerticalAlignment { var _key: Int; public static var firstTextBaseline: VerticalAlignment { fatalError() }; public static var lastTextBaseline: VerticalAlignment { fatalError() } }
public struct Semantics { public static var v6: Semantics { fatalError() }; public static var v7: Semantics { fatalError() }; public static var v8: Semantics { fatalError() } }
public func isLinkedOnOrAfter(_ s: Semantics) -> Bool { fatalError() }
// Returned and passed in a register by the real library; declared resilient, every invalidateProperties call
// handed it a stack address instead, so trait, size and safe-area changes were lost.
@frozen public struct ViewGraphRootValues {
  public var rawValue: UInt16
  public init(rawValue: UInt16) { self.rawValue = rawValue }
  public static var rootView: ViewGraphRootValues { fatalError() }
  public static var transform: ViewGraphRootValues { fatalError() }
  public static var safeArea: ViewGraphRootValues { fatalError() }
  public static var environment: ViewGraphRootValues { fatalError() }
  public static var containerSize: ViewGraphRootValues { fatalError() }
  public static var size: ViewGraphRootValues { fatalError() }
}
public struct _GraphInputs {}
public struct ViewGraphRenderContext { public var contentsScale: CGFloat { get { fatalError() } set {} } }
public struct _SceneRegion {}
public struct UnevenRoundedRectangle { public init(cornerRadii: RectangleCornerRadii, style: RoundedCornerStyle) {} }
public enum RoundedCornerStyle { case circular, continuous }
@frozen public struct Animation { var box: AnyObject; public static func easeInOut(duration: Double) -> Animation { fatalError() }; public static func easeIn(duration: Double) -> Animation { fatalError() }; public static func easeOut(duration: Double) -> Animation { fatalError() }; public static func linear(duration: Double) -> Animation { fatalError() } }
@frozen public struct Transaction { var elements: AnyObject? }
// Resilient enums: the client takes their case tags from the real library, so only the names matter here.
public enum ColorScheme { case light, dark }
public enum ColorSchemeContrast { case standard, increased }
public enum LayoutDirection { case leftToRight, rightToLeft }
public enum UserInterfaceSizeClass { case compact, regular }
public enum LegibilityWeight { case regular, bold }
public enum DynamicTypeSize { case xSmall, small, medium, large, xLarge, xxLarge, xxxLarge, accessibility1, accessibility2, accessibility3, accessibility4, accessibility5 }
public struct PlatformHitTestingOptions { public var requiresPointInside: Bool { get { fatalError() } set {} } }
@frozen public struct Color { var provider: AnyObject }

public struct EnvironmentValues {
  public init() {}
  public var pixelLength: CGFloat { fatalError() }
  public var colorScheme: ColorScheme { get { fatalError() } set {} }
  public var _colorSchemeContrast: ColorSchemeContrast { get { fatalError() } set {} }
  public var layoutDirection: LayoutDirection { get { fatalError() } set {} }
  public var horizontalSizeClass: UserInterfaceSizeClass? { get { fatalError() } set {} }
  public var verticalSizeClass: UserInterfaceSizeClass? { get { fatalError() } set {} }
  public var legibilityWeight: LegibilityWeight? { get { fatalError() } set {} }
  public var dynamicTypeSize: DynamicTypeSize { get { fatalError() } set {} }
  public var displayScale: CGFloat { get { fatalError() } set {} }
}
public protocol EnvironmentKey { associatedtype Value; static var defaultValue: Self.Value { get }; static func _valuesEqual(_ lhs: Self.Value, _ rhs: Self.Value) -> Bool }
extension EnvironmentKey { public static func _valuesEqual(_ lhs: Self.Value, _ rhs: Self.Value) -> Bool { false } }
public protocol View { associatedtype Body: View; var body: Self.Body { get } }

// MARK: classes
// Carried by UITraitCollection between a platform view host and the hosting views below it.
open class ViewGraphHostEnvironmentWrapper: NSObject {
  open var environment: EnvironmentValues { get { fatalError() } set {} }
  open var phase: ViewGraphHost.Phase { get { fatalError() } set {} }
  public override init() {}
}
open class ViewResponder {}
open class PlatformHitTestingManager { public init(owner: AnyObject) {} }

// MARK: protocols (requirement order = SwiftUICore method descriptor order)
public protocol GraphDelegate: AnyObject {}
public protocol ViewGraphDelegate: GraphDelegate {
  func `as`<T>(_ type: T.Type) -> T?
  func requestUpdate(after: Double)
  func setNeedsUpdate()
}
public protocol ViewGraphRootValueUpdater: ViewGraphDelegate {
  func updateRootView(); func updateEnvironment(); func updateTransform(); func updateSize(); func updateSafeArea()
  func updateContainerSize(); func updateFocusStore(); func updateFocusedItem(); func updateFocusedValues(); func updateAccessibilityEnvironment()
}
extension ViewGraphRootValueUpdater {
  public func invalidateProperties(_ values: ViewGraphRootValues, mayDeferUpdate: Bool) {}
  public func render(interval: Double, updateDisplayList: Bool, targetTimestamp: Time?) {}
  public func _sizeThatFits(_ size: ProposedViewSize) -> CGSize { .zero }
  public func _explicitAlignment(of alignment: VerticalAlignment, at size: CGSize) -> CGFloat? { nil }
}
public protocol ViewGraphHostDelegate: AnyObject { func updateGraphInputs(_ inputs: inout _GraphInputs) }
public protocol ViewGraphRenderDelegate: AnyObject {
  var renderingRootView: AnyObject { get }
  func updateRenderContext(_ context: inout ViewGraphRenderContext)
  func withMainThreadRender(wasAsync: Bool, _ body: () -> Time) -> Time
  func renderIntervalForDisplayLink(timestamp: Time) -> Double
}
public protocol RootSceneRegionProvider: AnyObject {
  func _rootExclusionSceneRegions() -> [_SceneRegion]
  func _rootSurfaceSceneRegions() -> [_SceneRegion]
  func _rootScreenSceneRegions() -> [_SceneRegion]
}
public protocol RootContainerShapeProvider { func rootContainerShape() -> UnevenRoundedRectangle }

open class ViewGraphHost {
  public init() {}
  public final var updateDelegate: (any ViewGraphRootValueUpdater)? { get { nil } set {} }
  public final var renderDelegate: (any ViewGraphRenderDelegate)? { get { nil } set {} }
  public final var delegate: (any ViewGraphHostDelegate)? { get { nil } set {} }
  public final var environment: EnvironmentValues { fatalError() }
  public final var initialInheritedEnvironment: EnvironmentValues? { get { nil } set {} }
  public final var accessibilityEnabled: Bool { get { false } set {} }
  public final var mayDeferUpdate: Bool { false }
  public final var isObservingGeometryChanges: Bool { false }
  public final func setUp() {}
  public final func clearDisplayLink() {}
  public final func clearUpdateTimer() {}
  public final func cancelAsyncRendering() {}
  public final func invalidateTransform() -> Bool { false }
  public final func invalidateRootContainerMargins() {}
  public final func invalidateLayoutRegions() {}
  public final func startUpdateTimer(delay: Double) {}
  public final func startDisplayLink(delay: Double, systemDisplayIdentifier: () -> String?, fallbackDisplayLink: (Any, Selector) -> CADisplayLink?) {}
  public final func nextRenderInterval(interval: () -> Double) -> Double { 0 }
  public final func setSafeAreaInsets(_ insets: EdgeInsets?, keyboardHeight: CGFloat?, cornerInsets: RectangleCornerInsets?) -> Bool { false }
  public final func setContainerSize(_ size: CGSize) {}
  public final func setProposedSize(_ size: CGSize) {}
  public final func setEnvironment(_ environment: EnvironmentValues, wrapper: ViewGraphHostEnvironmentWrapper) {}
  public final func asyncTransaction(_ transaction: Transaction, body: @escaping () -> Void) {}
  public final func updateRemovedState(isUnattached: Bool, isHiddenForReuse: Bool) {}
  public final func `as`<T>(_ type: T.Type) -> T? { nil }
  public struct Phase { var _v: Int }
  public enum Idiom { case a }
  public struct AssetCatalogConfiguration { public init(referenceBounds: CGRect, pointsPerInch: CGFloat, preferredArtworkSubtype: Int) {} }
}

// MARK: platform bridged environment keys (SwiftUICore: open class with two overridable static generics)
open class PlatformBridgedEnvironmentKeyDefinition {
  init(_internal: Void) {}
  public convenience init() { self.init(_internal: ()) }
  open class func read<K: EnvironmentKey>(for key: K.Type, from environment: EnvironmentValues) -> K.Value { fatalError() }
  open class func write<K: EnvironmentKey>(for key: K.Type, to environment: inout EnvironmentValues, value: K.Value) {}
}
extension EnvironmentValues {
  public subscript<K: EnvironmentKey>(key: K.Type) -> K.Value { get { fatalError() } set {} }
}

public struct ViewGraphHostUpdate { public static func lock() {}; public static func unlock() {} }

open class PlatformColorDefinition {
  open class func resolvedColor(_ color: AnyObject, environment: EnvironmentValues) -> Int? { nil }
}

// MARK: platform host (representables) and hit testing
@frozen public enum Axis : Int8 { case horizontal, vertical
  @frozen public struct Set : OptionSet { public let rawValue: Int8; public init(rawValue: Int8) { self.rawValue = rawValue } } }
public struct _LayoutTraits {
  public struct Dimension { public init(min: CGFloat, ideal: CGFloat, max: CGFloat) {} }
  public init() {}
  public init(width: Dimension, height: Dimension) {}
}
public struct CoreBaselineOffsetPair { public init(firstFromTop: CGFloat, lastFromBottom: CGFloat) {}; public static var zero: CoreBaselineOffsetPair { fatalError() } }
open class CorePlatformViewResponder { public init() {} }
extension ViewGraphHost {
  public struct LayoutInvalidator { public init(layoutComputer: AnyObject?) {}; public var layoutComputer: AnyObject? { get { nil } set {} }; public func invalidate() {} }
}
public protocol PlatformHitTestingContext { var event: AnyObject? { get }; func localPoint(in: AnyObject) -> CGPoint }
public protocol PlatformHitTestingEventProvider: AnyObject { var hitTestingEvent: AnyObject? { get } }
public protocol CoreViewRepresentableHost: AnyObject {
  associatedtype Content: CoreViewRepresentable
  init(_ provider: Content.PlatformViewProvider, host: (any ViewGraphRootValueUpdater)?, environment: EnvironmentValues, viewPhase: ViewGraphHost.Phase)
  var coreRepresentedViewProvider: Content.PlatformViewProvider { get }
  var coreLayoutInvalidator: ViewGraphHost.LayoutInvalidator? { get set }
  func coreLayoutTraits() -> _LayoutTraits
  func coreUpdateEnvironment(_ environment: EnvironmentValues, viewPhase: ViewGraphHost.Phase)
  func coreLayoutSizeThatFits(_ size: CGSize, fixedAxes: Axis.Set) -> CGSize
  func coreBaselineOffsets(at size: CGSize) -> CoreBaselineOffsetPair
  func coreUpdateSafeAreaInsets(_ insets: EdgeInsets)
  func coreInvalidateGeometry(transaction: Transaction)
}
public protocol CoreViewRepresentable: View {
  associatedtype PlatformViewProvider
  associatedtype Host: CoreViewRepresentableHost where Host.Content == Self
  associatedtype Coordinator
}
