// UIHostingViewBase: the object every SwiftUI 27 `_UIHostingView` owns (iOS 27 UIKitCore, Swift module UIKit).
// Re-implementation for iOS 16.7: it plumbs UIView/UIScene events into SwiftUICore's ViewGraphHost and answers
// ViewGraphHost's delegate/render callbacks. The flows follow UIKitCore 27 (disassembled); parts that need iOS 27-only UIKit
// features (UIUpdateLink, trait-usage tracking, keyboard layout guides, glass) take the iOS 16 fallback paths.
import Foundation
import CoreGraphics
import QuartzCore
import SwiftUICore

extension EnvironmentValues {
  // SwiftUICore's EnvironmentValues.override(with:).
  @_silgen_name("$s7SwiftUI17EnvironmentValuesVAAE8override4withyAC_tF")
  mutating func _encoreOverride(with other: EnvironmentValues)
}

// MARK: delegate
public protocol UIHostingViewBaseDelegate : AnyObject {
  func baseShouldDisableUIKitAnimationsWhenRendering(_ base: UIHostingViewBase) -> Bool
  func baseDidMoveToScene(_ base: UIHostingViewBase, oldScene: UIScene?, newScene: UIScene?)
  func baseSceneActivationStateDidChange(_ base: UIHostingViewBase, oldState: UIScene.ActivationState?, newState: UIScene.ActivationState?)
  func baseKeyboardSafeAreaDidChange(_ base: UIHostingViewBase, oldHeight: CGFloat, newHeight: CGFloat)
  func baseSceneBecameKey(_ base: UIHostingViewBase)
  func baseSceneResignedKey(_ base: UIHostingViewBase)
  func baseShouldAllowKeyboardSafeAreaAnimations(_ base: UIHostingViewBase) -> Bool
  func baseDidUpdateEnvironment(_ environment: inout EnvironmentValues)
  func baseKeyboardSafeAreaTransaction(_ base: UIHostingViewBase) -> Transaction?
  func baseShouldRenderForPreferences(_ base: UIHostingViewBase) -> Bool
}
extension UIHostingViewBaseDelegate {
  public func baseSceneActivationStateDidChange(_ base: UIHostingViewBase, oldState: UIScene.ActivationState?, newState: UIScene.ActivationState?) {}
  public func baseKeyboardSafeAreaDidChange(_ base: UIHostingViewBase, oldHeight: CGFloat, newHeight: CGFloat) {}
  public func baseSceneBecameKey(_ base: UIHostingViewBase) {}
  public func baseSceneResignedKey(_ base: UIHostingViewBase) {}
  public func baseShouldAllowKeyboardSafeAreaAnimations(_ base: UIHostingViewBase) -> Bool { false }
  public func baseDidUpdateEnvironment(_ environment: inout EnvironmentValues) {}
  public func baseKeyboardSafeAreaTransaction(_ base: UIHostingViewBase) -> Transaction? { nil }
  public func baseShouldRenderForPreferences(_ base: UIHostingViewBase) -> Bool { true }
}

// MARK: base
public class UIHostingViewBase : NSObject {
  public struct Options : OptionSet {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let allowUIKitAnimationsForSizeChanges = Options(rawValue: 1 << 0)
    public static let allowContainerShape = Options(rawValue: 1 << 1)
    public static let allowKeyboardSafeArea = Options(rawValue: 1 << 2)
    public static let allowUnregisteredGeometryChanges = Options(rawValue: 1 << 3)
    public static var `default`: Options { [.allowUIKitAnimationsForSizeChanges, .allowContainerShape, .allowKeyboardSafeArea] }
  }
  public struct Configuration {
    public var options: Options
    public var colorDefinition: PlatformColorDefinition.Type?
    public init() { options = .default; colorDefinition = nil }
  }
  public enum UpdateCycle {
    /// UIUpdateLink / update-cycle callbacks are iOS 27 only: report disabled so the base uses CATransaction/run-loop paths.
    public static var isEnabled: Bool { false }
    public static var useSetNeedsLayout: Bool { true }
    /// Runs `body` once before the current CATransaction commits (iOS 16: CFRunLoop before-waiting observer + implicit transaction).
    public static func addPreCommitObserver(_ body: @escaping () -> Void) { _encHostPreCommit(body, async: false) }
    public static func addPreCommitObserverOrAsyncMain(_ body: @escaping () -> Void) { _encHostPreCommit(body, async: true) }
  }

  public final weak var uiView: UIView?
  public final weak var delegate: (any UIHostingViewBaseDelegate)?
  public final var safeAreaRegions: SafeAreaRegions {
    get { unsafeBitCast(_safeAreaRegions, to: SafeAreaRegions.self) }
    set {
      let raw = unsafeBitCast(newValue, to: Int.self)
      guard raw != _safeAreaRegions else { return }
      _safeAreaRegions = raw
      if observedWindow != nil { _updateGeometryObservation() }
      viewGraph.updateDelegate?.invalidateProperties(ViewGraphRootValues(rawValue: ViewGraphRootValues.safeArea.rawValue | ViewGraphRootValues.containerSize.rawValue), mayDeferUpdate: true)
    }
  }
  public final let configuration: Configuration
  public final let viewGraph: ViewGraphHost
  public final var inheritedEnvironment: EnvironmentValues?
  public final var environmentOverride: EnvironmentValues?
  public final var traitCollectionOverride: UITraitCollection? {
    didSet { viewGraph.updateDelegate?.invalidateProperties(.environment, mayDeferUpdate: true) }
  }
  public final var canAdvanceTimeAutomatically: Bool = true
  public final var allowUIKitAnimationsForNextUpdate: Bool = false
  public final var isEnteringForeground: Bool = false
  public final var isExitingForeground: Bool = false
  public final var isCapturingSnapshots: Bool = false
  public final var isRotatingWindow: Bool = false
  public final var isResizingWindow: Bool = false
  public final var registeredForGeometryChanges: Bool = false
  public final var sceneActivationState: UIScene.ActivationState? { _sceneActivationState }
  public final var isHiddenForReuse: Bool = false {
    didSet {
      guard isHiddenForReuse != oldValue else { return }
      viewGraph.clearDisplayLink()
      viewGraph.updateRemovedState(isUnattached: uiView?.window == nil, isHiddenForReuse: isHiddenForReuse)
    }
  }
  public final var accessibilityEnabled: Bool {
    get { viewGraph.accessibilityEnabled }
    set { viewGraph.accessibilityEnabled = newValue }
  }
  public final var updateDelegate: (any ViewGraphRootValueUpdater)? {
    get { viewGraph.updateDelegate }
    set { viewGraph.updateDelegate = newValue }
  }
  public final var initialInheritedEnvironment: EnvironmentValues? {
    get { viewGraph.initialInheritedEnvironment }
    set { viewGraph.initialInheritedEnvironment = newValue }
  }
  public final var options: Options { configuration.options }
  public final var _updateFidelity: _UpdateFidelity = .milliseconds
  public final var updatesAtFullFidelity: Bool { true }

  // SafeAreaRegions raw bits: container = 1, keyboard = 2 (all = 3).
  private final var _safeAreaRegions: Int = 3
  private final var _sceneActivationState: UIScene.ActivationState?
  private final weak var observedWindow: UIWindow?
  private final weak var observedScene: UIWindowScene?
  private final var keyboardFrame: CGRect?
  private final var keyboardSeed: UInt32 = 0
  private final var _lastRenderSeconds: Double = 0
  private final var _isRenderingLayout = false
  private final var pendingPreferencesUpdate = false
  private final var notificationTokens: [NSObjectProtocol] = []

  public convenience init(viewGraph: ViewGraphHost, options: Options) {
    var configuration = Configuration()
    configuration.options = options
    self.init(viewGraph: viewGraph, configuration: configuration)
  }
  public init(viewGraph: ViewGraphHost, configuration: Configuration) {
    self.viewGraph = viewGraph
    self.configuration = configuration
    super.init()
  }
  deinit {
    for token in notificationTokens { NotificationCenter.default.removeObserver(token) }
  }

  // MARK: lifecycle
  public final func setUp() {
    viewGraph.renderDelegate = self
    viewGraph.delegate = self
    viewGraph.setUp()
    // NOTE: UIKit 27 also registers its gesture-recognizer container / component / core-interaction factories on the
    // view graph here (ViewGraphHost.setGestureRecognizerContainerFactory<A>(_:) ...). Those factories are not provided
    // by this seam yet, so SwiftUI gesture recognizers are created through SwiftUI's own fallbacks (if any).
  }
  public final func tearDown(uiView: UIView, updateDelegate: any ViewGraphRootValueUpdater) {
    viewGraph.clearDisplayLink()
    viewGraph.clearUpdateTimer()
    for token in notificationTokens { NotificationCenter.default.removeObserver(token) }
    notificationTokens.removeAll()
    observedWindow = nil
    observedScene = nil
    if self.uiView === uiView { self.uiView = nil }
  }
  public final func updateRemovedState(uiView: UIView?) {
    let unattached = (uiView?.window ?? self.uiView?.window) == nil
    viewGraph.clearDisplayLink()
    viewGraph.updateRemovedState(isUnattached: unattached, isHiddenForReuse: isHiddenForReuse)
  }

  public final func didMoveToWindow() {
    guard let view = uiView, let updater = viewGraph.updateDelegate else { return }
    let window = view.window
    let oldScene = observedScene
    let newScene = window?.windowScene
    if traitCollectionOverride != nil { traitCollectionOverride = nil }
    viewGraph.initialInheritedEnvironment = nil
    updater.invalidateProperties(.transform, mayDeferUpdate: true)
    if oldScene !== newScene {
      _unregisterSceneObservers()
      observedWindow = window
      observedScene = newScene
      if newScene != nil { _registerSceneObservers() }
      delegate?.baseDidMoveToScene(self, oldScene: oldScene, newScene: newScene)
      updateSceneActivationState()
    } else {
      observedWindow = window
    }
    updateRemovedState(uiView: view)
    requestUpdateForFidelity()
    if window == nil { isRotatingWindow = false }
    updater.invalidateProperties(.environment, mayDeferUpdate: true)
  }

  // MARK: updates
  public final var updatesWillBeVisible: Bool {
    guard let view = uiView, view.window != nil else { return false }
    if isHiddenForReuse || isEnteringForeground || isCapturingSnapshots { return false }
    if let state = _sceneActivationState, state == .background || state == .unattached { return false }
    return true
  }
  final func requestUpdateForFidelity() {
    guard updatesWillBeVisible else { return }
    viewGraph.updateDelegate?.requestUpdate(after: 0)
    viewGraph.clearDisplayLink()
    viewGraph.clearUpdateTimer()
    _setNeedsUpdate()
  }
  public final func _setNeedsUpdate() {
    guard let view = uiView else { return }
    viewGraph.cancelAsyncRendering()
    if updatesWillBeVisible {
      view.setNeedsLayout()
    } else {
      DispatchQueue.main.async { [weak self] in
        guard let self = self, self.updatesWillBeVisible else { return }
        self.uiView?.setNeedsLayout()
      }
    }
  }
  public final func _requestUpdate(after delay: Double) {
    ViewGraphHostUpdate.lock()
    defer { ViewGraphHostUpdate.unlock() }
    let scaled = delay * UIAnimationDragCoefficient()
    if viewGraph.mayDeferUpdate {
      if uiView?.window != nil { startDisplayLink(delay: scaled) } else { startUpdateTimer(delay: scaled) }
    } else if delay > 0 || _isRenderingLayout {
      // A later update, or one asked for while laying out (TimelineView's next frame), must not become
      // setNeedsLayout: UIKit would lay out again at once, forever. The timer stays on the main thread; the
      // display link may render off it, which ran an app's own layout on a background thread.
      startUpdateTimer(delay: scaled)
    } else {
      _setNeedsUpdate()
    }
  }
  public final func startDisplayLink(delay: Double) {
    let screen = uiView?.window?.screen
    viewGraph.startDisplayLink(delay: delay, systemDisplayIdentifier: { nil }) { target, selector in
      screen?.displayLink(withTarget: target, selector: selector)
    }
  }
  public final func startUpdateTimer(delay: Double) { viewGraph.startUpdateTimer(delay: delay) }
  public final func clearDisplayLink() { viewGraph.clearDisplayLink() }
  public final func clearUpdateTimer() { viewGraph.clearUpdateTimer() }

  public final func layoutSubviews() {
    guard let updater = viewGraph.updateDelegate else { return }
    guard let view = uiView, view.window != nil, canAdvanceTimeAutomatically else { return }
    ViewGraphHostUpdate.lock()
    viewGraph.cancelAsyncRendering()
    // UIKit can attach a pre-sized view without another frame change.
    viewGraph.setProposedSize(view.bounds.size)
    viewGraph.setContainerSize(view.bounds.size)
    let interval = viewGraph.nextRenderInterval { _encHostInterval(&_lastRenderSeconds) }
    _isRenderingLayout = true
    updater.render(interval: interval, updateDisplayList: true, targetTimestamp: nil)
    _isRenderingLayout = false
    ViewGraphHostUpdate.unlock()
  }
  public final func renderForPreferences(updateDisplayList: Bool) {
    guard delegate?.baseShouldRenderForPreferences(self) ?? true else { return }
    guard let updater = viewGraph.updateDelegate else { return }
    let interval = viewGraph.nextRenderInterval { _encHostInterval(&_lastRenderSeconds) }
    updater.render(interval: interval, updateDisplayList: updateDisplayList, targetTimestamp: nil)
  }

  // MARK: size
  public final func sizeThatFits(_ size: CGSize) -> CGSize {
    guard let updater = viewGraph.updateDelegate else { return .zero }
    func dimension(_ value: CGFloat) -> CGFloat? {
      value.isFinite && value < .greatestFiniteMagnitude ? max(0, value) : nil
    }
    return updater._sizeThatFits(ProposedViewSize(width: dimension(size.width), height: dimension(size.height)))
  }
  public final func _layoutSizeThatFits(_ size: CGSize, fixedAxes: _UILayoutAxes) -> CGSize {
    var fitted = sizeThatFits(size)
    if fixedAxes.rawValue & 1 != 0 { fitted.width = size.width }
    if fixedAxes.rawValue & 2 != 0 { fitted.height = size.height }
    return fitted
  }
  public final var _layoutHeightDependsOnWidth: Bool { true }
  public final var _axesForDerivingIntrinsicContentSizeFromLayoutSize: _UILayoutAxes { _UILayoutAxes(rawValue: 3) }
  public final func _updateSize() {
    guard let view = uiView else { return }
    viewGraph.setProposedSize(view.bounds.size)
  }
  public final func _updateContainerSize() {
    guard let view = uiView else { return }
    viewGraph.setContainerSize(view.bounds.size)
  }
  public final func _baselineOffsets(at size: CGSize) -> _UIBaselineOffsetPair {
    guard let updater = viewGraph.updateDelegate else { return _UIBaselineOffsetPair(firstBaselineOffsetFromTop: 0, lastBaselineOffsetFromBottom: 0) }
    let fitted = updater._sizeThatFits(.unspecified)
    let first = updater._explicitAlignment(of: .firstTextBaseline, at: fitted)
    let last = updater._explicitAlignment(of: .lastTextBaseline, at: fitted)
    return _UIBaselineOffsetPair(firstBaselineOffsetFromTop: first ?? 0, lastBaselineOffsetFromBottom: last.map { fitted.height - $0 } ?? 0)
  }

  // MARK: geometry / traits notifications (forwarded from the hosting UIView)
  public final func frameDidChange(oldValue: CGRect) {
    guard let view = uiView, view.frame != oldValue else { return }
    viewGraph.updateDelegate?.invalidateProperties(
      ViewGraphRootValues(rawValue: ViewGraphRootValues.size.rawValue | ViewGraphRootValues.containerSize.rawValue | ViewGraphRootValues.safeArea.rawValue | ViewGraphRootValues.transform.rawValue),
      mayDeferUpdate: true)
  }
  public final func boundsDidChange(oldValue: CGRect) { frameDidChange(oldValue: oldValue) }
  public final func transformDidChange(oldValue: CGAffineTransform) {
    guard let view = uiView, view.transform != oldValue else { return }
    viewGraph.updateDelegate?.invalidateProperties(.transform, mayDeferUpdate: true)
  }
  public final func transform3DDidChange(oldValue: CATransform3D) {
    guard let view = uiView, !CATransform3DEqualToTransform(view.layer.transform, oldValue) else { return }
    viewGraph.updateDelegate?.invalidateProperties(.transform, mayDeferUpdate: true)
  }
  public final func clipsToBoundsDidChange(oldValue: Bool) {
    guard uiView?.clipsToBounds != oldValue else { return }
    viewGraph.updateDelegate?.invalidateProperties(.environment, mayDeferUpdate: true)
  }
  public final func tintColorDidChange() { viewGraph.updateDelegate?.invalidateProperties(.environment, mayDeferUpdate: true) }
  public final func traitCollectionDidChange(_ previous: UITraitCollection?) { invalidateEnvironmentDueToTraitChange() }
  public final func invalidateEnvironmentDueToTraitChange() { viewGraph.updateDelegate?.invalidateProperties(.environment, mayDeferUpdate: true) }
  public final func safeAreaInsetsDidChange() {
    viewGraph.updateDelegate?.invalidateProperties(
      ViewGraphRootValues(rawValue: ViewGraphRootValues.safeArea.rawValue | ViewGraphRootValues.containerSize.rawValue | ViewGraphRootValues.transform.rawValue),
      mayDeferUpdate: true)
  }
  public final func contentMarginsDidChange() { viewGraph.invalidateRootContainerMargins() }
  public final func _sceneRegionsDidChange() { viewGraph.invalidateLayoutRegions() }
  public final func _geometryChanged(_ info: UnsafeRawPointer, forAncestor ancestor: UIView?) {
    guard viewGraph.isObservingGeometryChanges else { return }
    viewGraph.updateDelegate?.invalidateProperties(
      ViewGraphRootValues(rawValue: ViewGraphRootValues.transform.rawValue | ViewGraphRootValues.safeArea.rawValue),
      mayDeferUpdate: true)
    viewGraph.invalidateLayoutRegions()
  }
  public final func _updateTransform() { _ = viewGraph.invalidateTransform() }
  final func updateTransformWithoutGeometryObservation() { _ = viewGraph.invalidateTransform() }
  public final func __boundingPathMayHaveChanged(for view: UIView?, relativeToBoundsOriginOnly: Bool) {
    viewGraph.updateDelegate?.invalidateProperties(.transform, mayDeferUpdate: true)
  }

  // MARK: safe area
  public final var _containerSafeArea: EdgeInsets {
    guard let view = uiView else { return EdgeInsets() }
    let insets = view.safeAreaInsets
    let isRTL = view.effectiveUserInterfaceLayoutDirection == .rightToLeft
    return EdgeInsets(top: insets.top, leading: isRTL ? insets.right : insets.left, bottom: insets.bottom, trailing: isRTL ? insets.left : insets.right)
  }
  public final var _shouldUpdateKeyboardSafeArea: Bool { options.contains(.allowKeyboardSafeArea) && (_safeAreaRegions & 2) != 0 }
  public final var _keyboardSafeAreaHeight: CGFloat {
    guard _shouldUpdateKeyboardSafeArea, let view = uiView, view.window != nil, let frame = keyboardFrame, !frame.isEmpty else { return 0 }
    let inView = view.convert(frame, from: nil)
    return max(0, view.bounds.maxY - inView.minY)
  }
  public final func _updateSafeArea(container: () -> EdgeInsets, keyboardHeight: () -> CGFloat) {
    guard uiView != nil else { return }
    let insets: EdgeInsets? = (_safeAreaRegions & 1) != 0 ? container() : nil
    let keyboard: CGFloat? = (_safeAreaRegions & 2) != 0 ? keyboardHeight() : nil
    _ = viewGraph.setSafeAreaInsets(insets, keyboardHeight: keyboard, cornerInsets: nil)
  }
  final func setKeyboardFrame(_ frame: CGRect?, seed: UInt32) -> Bool {
    guard seed != keyboardSeed || frame != keyboardFrame else { return false }
    let old = _keyboardSafeAreaHeight
    keyboardFrame = frame
    keyboardSeed = seed
    let new = _keyboardSafeAreaHeight
    if old != new { delegate?.baseKeyboardSafeAreaDidChange(self, oldHeight: old, newHeight: new) }
    return old != new
  }

  // MARK: environment
  public final func _updateEnvironment() {
    var environment = _startUpdateEnvironment()
    _updateEnvironment(&environment)
    delegate?.baseDidUpdateEnvironment(&environment)
    _endUpdateEnvironment(environment)
  }
  final func _startUpdateEnvironment() -> EnvironmentValues {
    var environment = EnvironmentValues()
    // As UIKit 27: start from the environment of the platform view host above, if there is one.
    if let inherited = inheritedEnvironment ?? _inheritedWrapper?.environment ?? initialInheritedEnvironment { environment = inherited }
    if let override = environmentOverride { environment._encoreOverride(with: override) }
    return environment
  }
  final func _updateEnvironment(_ environment: inout EnvironmentValues) {
    // UIKit 27 here fills viewGraphIdiom, asset catalog configuration, rendering root view, accent/tint colors,
    // tintAdjustmentMode, isLowPowerModeEnabled, glassDiffusion and appearsActive from the hosting view.
    // That needs mutating EnvironmentValues setters that the stub module does not expose yet; the trait-derived values
    // arrive through the inherited trait collection (see TraitsPlus.swift).
  }
  final func _endUpdateEnvironment(_ environment: EnvironmentValues) {
    viewGraph.setEnvironment(environment, wrapper: _inheritedWrapper ?? ViewGraphHostEnvironmentWrapper())
  }
  private final var _inheritedWrapper: ViewGraphHostEnvironmentWrapper? {
    (traitCollectionOverride ?? uiView?.traitCollection)?._environmentWrapper as? ViewGraphHostEnvironmentWrapper
  }

  // MARK: scene state
  final func updateSceneActivationState() {
    let old = _sceneActivationState
    let new = observedScene?.activationState
    guard old != new else { return }
    _sceneActivationState = new
    delegate?.baseSceneActivationStateDidChange(self, oldState: old, newState: new)
    requestUpdateForFidelity()
  }
  final func _sceneDidActivate() { updateSceneActivationState(); isEnteringForeground = false }
  final func _sceneWillDeactivate() { updateSceneActivationState() }
  final func _sceneWillEnterForeground() { isEnteringForeground = true; updateSceneActivationState() }
  final func _sceneDidEnterBackground() { isEnteringForeground = false; updateSceneActivationState() }
  private func _registerSceneObservers() {
    guard let scene = observedScene else { return }
    let center = NotificationCenter.default
    let names: [(Notification.Name, (UIHostingViewBase) -> () -> Void)] = [
      (UIScene.didActivateNotification, UIHostingViewBase._sceneDidActivate),
      (UIScene.willDeactivateNotification, UIHostingViewBase._sceneWillDeactivate),
      (UIScene.willEnterForegroundNotification, UIHostingViewBase._sceneWillEnterForeground),
      (UIScene.didEnterBackgroundNotification, UIHostingViewBase._sceneDidEnterBackground),
    ]
    for (name, handler) in names {
      notificationTokens.append(center.addObserver(forName: name, object: scene, queue: .main) { [weak self] _ in
        guard let self = self else { return }
        handler(self)()
      })
    }
    notificationTokens.append(center.addObserver(forName: UIWindow.didBecomeKeyNotification, object: nil, queue: .main) { [weak self] note in
      guard let self = self, let window = note.object as? UIWindow, window === self.uiView?.window else { return }
      self.delegate?.baseSceneBecameKey(self)
    })
    notificationTokens.append(center.addObserver(forName: UIWindow.didResignKeyNotification, object: nil, queue: .main) { [weak self] note in
      guard let self = self, let window = note.object as? UIWindow, window === self.uiView?.window else { return }
      self.delegate?.baseSceneResignedKey(self)
    })
  }
  private func _unregisterSceneObservers() {
    for token in notificationTokens { NotificationCenter.default.removeObserver(token) }
    notificationTokens.removeAll()
  }
  private func _updateGeometryObservation() {}

  public final func _as<T>(_ type: T.Type) -> T? { viewGraph.as(type) ?? (self as? T) }

  // MARK: UIKit animations
  final func beginAllowUIKitAnimations() { _allowUIKitAnimations += 1 }
  final func endAllowUIKitAnimations() { _allowUIKitAnimations = max(0, _allowUIKitAnimations - 1) }
  final func defaultShouldDisableUIKitAnimationsWhenRendering() -> Bool { _allowUIKitAnimations == 0 }
  private final var _allowUIKitAnimations: Int32 = 0
}

// MARK: ViewGraphHost protocol conformances
extension UIHostingViewBase : ViewGraphHostDelegate {
  public func updateGraphInputs(_ inputs: inout _GraphInputs) {}
}
extension UIHostingViewBase : ViewGraphRenderDelegate {
  public var renderingRootView: AnyObject { uiView ?? self }
  public func updateRenderContext(_ context: inout ViewGraphRenderContext) {
    context.contentsScale = uiView?.window?.screen.scale ?? UIScreen.main.scale
  }
  public func withMainThreadRender(wasAsync: Bool, _ body: () -> Time) -> Time {
    if (delegate?.baseShouldDisableUIKitAnimationsWhenRendering(self) ?? false) && !allowUIKitAnimationsForNextUpdate {
      var result = Time.zero
      UIView.performWithoutAnimation { result = body() }
      return result
    }
    return body()
  }
  public func renderIntervalForDisplayLink(timestamp: Time) -> Double { 0 }
}
extension UIHostingViewBase : RootSceneRegionProvider {
  public func _rootExclusionSceneRegions() -> [_SceneRegion] { [] }
  public func _rootSurfaceSceneRegions() -> [_SceneRegion] { [] }
  public func _rootScreenSceneRegions() -> [_SceneRegion] { [] }
}
extension UIHostingViewBase : RootContainerShapeProvider {
  public func rootContainerShape() -> UnevenRoundedRectangle {
    UnevenRoundedRectangle(cornerRadii: RectangleCornerRadii(topLeft: 0, topRight: 0, bottomRight: 0, bottomLeft: 0), style: .continuous)
  }
}

// MARK: pre-commit scheduling (iOS 16 replacement for UIUpdateSequence items)
private func _encHostPreCommit(_ body: @escaping () -> Void, async asyncMain: Bool) {
  if asyncMain || !Thread.isMainThread {
    DispatchQueue.main.async(execute: body)
    return
  }
  CATransaction.begin()
  CATransaction.setCompletionBlock(nil)
  var fired = false
  let observer = CFRunLoopObserverCreateWithHandler(kCFAllocatorDefault, CFRunLoopActivity.beforeWaiting.rawValue, false, 0) { _, _ in
    if !fired { fired = true; body() }
  }
  CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .commonModes)
  CATransaction.commit()
}

/// Seconds since the previous render (0 on the first call): the interval SwiftUI advances its animation clock by.
private func _encHostInterval(_ last: inout Double) -> Double {
  let now = CACurrentMediaTime()
  defer { last = now }
  return last == 0 ? 0 : now - last
}
