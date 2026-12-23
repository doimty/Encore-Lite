// Small SwiftUI <-> UIKit bridges of the hosting cluster (iOS 27 UIKitCore): animation/transaction bridging,
// scroll-edge-effect environment plumbing, bar button metrics.
import Foundation
import CoreGraphics
import SwiftUICore

// MARK: UIView animation <-> SwiftUI Animation
extension Transaction {
  /// UIKit 27 derives the transaction from the UIView animation in progress (UIView._currentAnimationDuration etc.).
  /// iOS 16 exposes no such state; "no UIView animation" is the safe answer.
  public static var currentUIViewTransaction: Transaction? { nil }
}
extension Animation {
  public static func uiViewAnimation(curve: UIView.AnimationCurve, duration: Double) -> Animation? {
    switch curve {
    case .easeIn: return .easeIn(duration: duration)
    case .easeOut: return .easeOut(duration: duration)
    case .linear: return .linear(duration: duration)
    default: return .easeInOut(duration: duration)
    }
  }
}
extension UIView {
  /// Runs `animations` with a UIKit animation approximating `bridgedAnimation` (iOS 16 cannot import a SwiftUI Animation).
  /// `completion` receives (finished, retargeted-or-not): UIKit 27 reports both flags.
  public static func animate(bridgedAnimation: Animation, animations: @escaping () -> Void, completion: @escaping (Bool, Bool) -> Void) {
    UIView.animate(withDuration: 0.35, delay: 0, options: [.allowUserInteraction, .beginFromCurrentState], animations: animations) { finished in
      completion(finished, finished)
    }
  }
}

// MARK: scroll edge effect container proxy (iOS 26+ scroll pockets; inert on iOS 16)
public struct _UIScrollEdgeEffectContainerProxy {
  let interaction: _UIScrollPocketContainerInteraction
  public init(_ interaction: _UIScrollPocketContainerInteraction) { self.interaction = interaction }
}
private struct _EncoreScrollEdgeEffectContainerProxyKey : EnvironmentKey {
  static var defaultValue: _UIScrollEdgeEffectContainerProxy? { nil }
}
extension EnvironmentValues {
  public var _scrollEdgeEffectContainerProxy: _UIScrollEdgeEffectContainerProxy? {
    get { self[_EncoreScrollEdgeEffectContainerProxyKey.self] }
    set { self[_EncoreScrollEdgeEffectContainerProxyKey.self] = newValue }
  }
}
extension View {
  /// UIKit 27 attaches a tag receiver that registers the view's scroll edge effect tags; with no scroll pockets on iOS 16 the view is unchanged.
  public func _uiScrollEdgeEffectTagReceiver() -> some View { self }
}


extension UIView {
  /// iOS 27 Writing Tools / intelligence: the focused item of a hosted view hierarchy. None on iOS 16.
  public var _intelligenceHostedFocusedItem: UIFocusItem? { nil }
}
