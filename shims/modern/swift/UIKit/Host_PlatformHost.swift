// Platform view hosting (UIViewRepresentable / UIViewControllerRepresentable) and hit testing of SwiftUI 27 on iOS 16.
import Foundation
import CoreGraphics
import SwiftUICore

// MARK: view controller provider
public protocol UICoreViewControllerProvider {
  var coreUIViewController: UIViewController? { get }
}

// MARK: hit testing
public struct UIPlatformHitTestingContext : PlatformHitTestingContext {
  public let globalPoint: CGPoint
  public let radius: CGFloat
  public let event: AnyObject?
  public let window: UIWindow
  public init(globalPoint: CGPoint, event: UIEvent?, in window: UIWindow) {
    self.globalPoint = globalPoint; self.radius = 0; self.event = event; self.window = window
  }
  public init(globalPoint: CGPoint, radius: CGFloat, in window: UIWindow) {
    self.globalPoint = globalPoint; self.radius = radius; self.event = nil; self.window = window
  }
  public init(context: _UIHitTestContext, in window: UIWindow) {
    self.globalPoint = context.point; self.radius = context.radius; self.event = context.event; self.window = window
  }
  public func localPoint(in object: AnyObject) -> CGPoint {
    guard let view = object as? UIView else { return globalPoint }
    return view.convert(globalPoint, from: window)
  }
  public func containsPoint(in object: AnyObject) -> Bool {
    guard let view = object as? UIView else { return false }
    return view.point(inside: localPoint(in: view), with: event as? UIEvent)
  }
}

public protocol UIPlatformHitTestingManagedView : UIView, PlatformHitTestingEventProvider {
  var hitTestingManager: PlatformHitTestingManager { get }
  func hitTestingOptions(for context: UIPlatformHitTestingContext) -> PlatformHitTestingOptions
  func hitTestingResponder() -> ViewResponder?
  func superHitTest(_ point: CGPoint, with event: UIEvent?) -> UIView?
}
extension UIPlatformHitTestingManagedView {
  /// UIKit 27 routes the hit test through SwiftUI's PlatformHitTestingManager so SwiftUI can claim or pass through hits.
  /// iOS 16: the platform hit test is the system one (SwiftUI's responder tree is consulted by its own gesture machinery).
  public func managedHitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
    superHitTest(point, with: event)
  }
  public func managedSecondaryHitTest(with context: _UIHitTestContext) -> (UIResponder & _UIGestureRecognizerContainer)? { nil }
}

// MARK: platform host
@_silgen_name("encoreChildOverride")
private func _encoreChildOverride(_ environment: EnvironmentValues, _ wrapper: ViewGraphHostEnvironmentWrapper) -> UITraitCollection
// Defined in shims/modern/uikit/TraitsPlus.swift, a separate compilation of module UIKit.
@_silgen_name("encoreResolvedTraits")
private func _encoreResolvedTraits(_ base: UITraitCollection, _ environment: EnvironmentValues, _ wrapper: ViewGraphHostEnvironmentWrapper) -> UITraitCollection

open class UICorePlatformViewHost<Representable : CoreViewRepresentable> : _UIConstraintBasedLayoutHostingView, UIPlatformHitTestingManagedView {
  public final let coreRepresentedViewProvider: Representable.PlatformViewProvider
  open var host: (any ViewGraphRootValueUpdater)?
  open var coreResponder: CorePlatformViewResponder?
  open var coreLayoutInvalidator: ViewGraphHost.LayoutInvalidator?
  public final var environment: EnvironmentValues
  public final var viewPhase: ViewGraphHost.Phase
  private final var _safeAreaInsetsStorage = UIEdgeInsets.zero
  private final var _invalidationPending = false
  private final var _childWrapper: ViewGraphHostEnvironmentWrapper?

  public required init(_ provider: Representable.PlatformViewProvider, host: (any ViewGraphRootValueUpdater)?, environment: EnvironmentValues, viewPhase: ViewGraphHost.Phase) {
    self.coreRepresentedViewProvider = provider
    self.host = host
    self.environment = environment
    self.viewPhase = viewPhase
    super.init(frame: .zero)
    if let hosted = (provider as? UIView) ?? (provider as? UIViewController)?.view { addSubview(hosted) }
  }
  public required init?(coder: NSCoder) { return nil }

  open var representedView: UIView {
    if let view = coreRepresentedViewProvider as? UIView { return view }
    if let controller = coreRepresentedViewProvider as? UIViewController { return controller.view }
    return self
  }
  public final var coreRepresentedView: AnyObject { representedView }

  open func updateNestedHosts(_ values: ViewGraphRootValues) {}
  open func enqueueLayoutInvalidation() {
    guard !_invalidationPending else { return }
    _invalidationPending = true
    DispatchQueue.main.async { [weak self] in
      guard let self = self else { return }
      self._invalidationPending = false
      self.setNeedsLayout()
      self.coreLayoutInvalidator?.invalidate()
    }
  }
  open func makeEnvironmentWrapper(_ environment: EnvironmentValues, viewPhase: ViewGraphHost.Phase) -> ViewGraphHostEnvironmentWrapper {
    let wrapper = ViewGraphHostEnvironmentWrapper()
    wrapper.environment = environment
    wrapper.phase = viewPhase
    return wrapper
  }
  open func resolvedTraitCollection(baseTraitCollection: UITraitCollection, environment: EnvironmentValues, wrapper: ViewGraphHostEnvironmentWrapper) -> UITraitCollection {
    _encoreResolvedTraits(baseTraitCollection, environment, wrapper)
  }
  // Everything under this host inherits the SwiftUI environment at this point of the graph through its traits.
  open override func _traitCollection(forChildEnvironment child: Any) -> UITraitCollection {
    let wrapper = _childWrapper ?? makeEnvironmentWrapper(environment, viewPhase: viewPhase)
    _childWrapper = wrapper
    return resolvedTraitCollection(baseTraitCollection: super._traitCollection(forChildEnvironment: child), environment: environment, wrapper: wrapper)
  }
  open func hitTestingOptions(for context: UIPlatformHitTestingContext) -> PlatformHitTestingOptions { fatalError("unavailable on iOS 16 seam") }
  open func hitTestingResponder() -> ViewResponder? { nil }
  public var hitTestingManager: PlatformHitTestingManager { _hitTestingManager }
  private lazy var _hitTestingManager = PlatformHitTestingManager(owner: self)
  public var hitTestingEvent: AnyObject? { nil }
  public func superHitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? { super.hitTest(point, with: event) }
  open override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? { managedHitTest(point, with: event) }

  // A represented view controller is a child of the controller whose view this host is in, as in UIKit 27. Apps find
  // their own controllers by walking `children`, and `navigationController` and presentation go through `parent`.
  // One that the app has placed in a parent itself is left alone.
  private final weak var _adoptedBy: UIViewController?
  private final func _adoptController() {
    guard let controller = coreRepresentedViewProvider as? UIViewController, controller.parent == nil else { return }
    var responder = superview as UIResponder?
    while let current = responder, !(current is UIViewController) { responder = current.next }
    guard let parent = responder as? UIViewController, parent !== controller else { return }
    _adoptedBy = parent
    _overrideChildTraits()
    parent.addChild(controller)
    controller.didMove(toParent: parent)
  }
  // A child controller inherits from its parent controller and not from this view, so the parent has to be told.
  private final func _overrideChildTraits() {
    guard let parent = _adoptedBy, let controller = coreRepresentedViewProvider as? UIViewController else { return }
    let wrapper = _childWrapper ?? makeEnvironmentWrapper(environment, viewPhase: viewPhase)
    _childWrapper = wrapper
    parent.setOverrideTraitCollection(_encoreChildOverride(environment, wrapper), forChild: controller)
  }
  open override func didMoveToWindow() {
    super.didMoveToWindow()
    if window != nil { _adoptController() }
  }
  open override func willMove(toWindow newWindow: UIWindow?) {
    super.willMove(toWindow: newWindow)
    guard newWindow == nil, let parent = _adoptedBy, let controller = coreRepresentedViewProvider as? UIViewController else { return }
    _adoptedBy = nil
    parent.setOverrideTraitCollection(nil, forChild: controller)
    guard controller.parent === parent else { return }
    controller.willMove(toParent: nil)
    controller.removeFromParent()
  }

  // coreLayoutTraits measures the intrinsic size, which can change after SwiftUI has asked: a Menu's button is empty until
  // its own nested content arrives, and stayed at zero.
  open override func _intrinsicContentSizeInvalidated(forChildView view: UIView) {
    super._intrinsicContentSizeInvalidated(forChildView: view)
    enqueueLayoutInvalidation()
  }

  open override func layoutSubviews() {
    super.layoutSubviews()
    representedView === self ? () : { representedView.frame = bounds }()
  }
  open override func sizeThatFits(_ size: CGSize) -> CGSize { representedView === self ? size : representedView.sizeThatFits(size) }
}
extension UICorePlatformViewHost : UICoreViewControllerProvider {
  public var coreUIViewController: UIViewController? { coreRepresentedViewProvider as? UIViewController }
}
extension UICorePlatformViewHost : CoreViewRepresentableHost {
  public typealias Content = Representable
  // SwiftUI sizes a platform view from these, as UIKit 27 derives them: the intrinsic size is the ideal, and a
  // high hugging or compression priority pins that side of the range. Empty traits have an ideal of zero, which
  // left every Toggle's switch with no frame, spilling off the screen.
  public func coreLayoutTraits() -> _LayoutTraits {
    let view = representedView
    guard view !== self else { return _LayoutTraits() }
    let intrinsic = view.intrinsicContentSize
    func dimension(_ length: CGFloat, _ axis: NSLayoutConstraint.Axis) -> _LayoutTraits.Dimension {
      guard length != UIView.noIntrinsicMetric else { return _LayoutTraits.Dimension(min: 0, ideal: 0, max: .infinity) }
      let pinnedBelow = view.contentCompressionResistancePriority(for: axis).rawValue >= UILayoutPriority.defaultHigh.rawValue
      let pinnedAbove = view.contentHuggingPriority(for: axis).rawValue >= UILayoutPriority.defaultHigh.rawValue
      return _LayoutTraits.Dimension(min: pinnedBelow ? length : 0, ideal: length, max: pinnedAbove ? length : .infinity)
    }
    return _LayoutTraits(width: dimension(intrinsic.width, .horizontal), height: dimension(intrinsic.height, .vertical))
  }
  public func coreUpdateEnvironment(_ environment: EnvironmentValues, viewPhase: ViewGraphHost.Phase) {
    self.environment = environment
    self.viewPhase = viewPhase
    let wrapper = makeEnvironmentWrapper(environment, viewPhase: viewPhase)
    if let old = _childWrapper, old.isEqual(wrapper) { return }
    _childWrapper = wrapper
    _overrideChildTraits()
    _noteTraitsDidChangeRecursively()
  }
  public func coreLayoutSizeThatFits(_ size: CGSize, fixedAxes: Axis.Set) -> CGSize { sizeThatFits(size) }
  public func coreBaselineOffsets(at size: CGSize) -> CoreBaselineOffsetPair { .zero }
  public func coreUpdateSafeAreaInsets(_ insets: EdgeInsets) {}
  public func coreInvalidateGeometry(transaction: Transaction) { enqueueLayoutInvalidation() }
}
