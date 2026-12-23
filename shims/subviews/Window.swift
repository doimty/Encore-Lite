import SwiftUI
import UIKit

public nonisolated(unsafe) var encoreContentProvider: (() -> Any)? = nil

extension WindowGroup {
  @_silgen_name("$s7SwiftUI11WindowGroupV2id5title11lazyContentACyxGSSSg_AA4TextVSgxyctcfC")
  public init(encoreID id: String?, title: Text?, lazyContent: @escaping () -> Content) {
    #if ENCORE_MOBILE
    let lazyContent = trackedBuilder(lazyContent)
    #else
    encoreContentProvider = { lazyContent() }
    #endif
    if let id {
      if let title {
        self.init(title, id: id, content: lazyContent)
      } else {
        self.init(id: id, content: lazyContent)
      }
    } else {
      if let title {
        self.init(title, content: lazyContent)
      } else {
        self.init(content: lazyContent)
      }
    }
  }
}

#if !ENCORE_MOBILE
// iOS 16 WindowGroup eagerly evaluates its builder. Retain the lazy builder
// and refresh only the normal SwiftUI scene, never a keyboard or overlay window.
// A retained presentation host may be re-used during a sheet-to-sheet
// transition. UIKit 16 raises an exception if presented twice by its owner.
@MainActor private final class SceneHost<Root: View>: UIHostingController<Root> {
    override func present(_ child: UIViewController, animated: Bool, completion: (() -> Void)? = nil) {
        if child.presentingViewController === self && presentedViewController === child {
            if child.isBeingDismissed, let transition = child.transitionCoordinator {
                transition.animate(alongsideTransition: nil) { [weak self] _ in
                    guard let self else { return }
                    if child.presentingViewController == nil && self.presentedViewController == nil {
                        self.present(child, animated: animated, completion: completion)
                    } else { completion?() }
                }
            } else if let completion { DispatchQueue.main.async { completion() } }
            return
        }
        // An anchored menu owns a separate window above the presenting
        // scene. UIKit 16 does not dismiss it when a sheet opens beneath it.
        if presentedViewController == nil, let scene = viewIfLoaded?.window?.windowScene {
            for menu in scene.windows where !menu.isHidden &&
                String(describing: type(of: menu)) == "ElevatedPresentationWindow" {
                guard let owner = menu.rootViewController,
                      let popup = owner.presentedViewController,
                      !popup.isBeingDismissed, popup.presentedViewController == nil,
                      menu.subviews.contains(where: { container in
                          container.subviews.contains { String(describing: type(of: $0)) == "AnchoredZoomPresentationChromeView" }
                      }) else { continue }
                owner.dismiss(animated: false)
            }
        }
        super.present(child, animated: animated, completion: completion)
    }
}

private var refreshPending = false
private var applyingContent = false
private weak var sceneWindow: UIWindow?

@MainActor private func applyRoot<V: View>(_ value: V) {
    if sceneWindow == nil {
        sceneWindow = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
            .first { window in
                guard window.windowLevel == .normal, !window.isHidden,
                      let controller = window.rootViewController else { return false }
                return controller is SceneHost<V> || String(reflecting: type(of: controller)).contains("UIHostingController")
            }
    }
    guard let window = sceneWindow else { return }
    if let current = window.rootViewController as? UIHostingController<V> {
        current.rootView = value
        current.view.setNeedsLayout()
        current.view.layoutIfNeeded()
    } else {
        #if TRACE_LAYOUT
        replacements += 1
        #endif
        window.rootViewController = SceneHost(rootView: value)
    }
}

@_cdecl("encore_observation_changed")
public func encoreObservationChanged() {
    if Thread.isMainThread && applyingContent { return }
    DispatchQueue.main.async {
        #if TRACE_LAYOUT
        traceLayout()
        #endif
        if refreshPending { return }
        refreshPending = true
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(45)) {
            applyingContent = true
            defer {
                applyingContent = false
                refreshPending = false
            }
            guard let value = encoreContentProvider?() as? any View else { return }
            _openExistential(value, do: applyRoot)
        }
    }
}

@_cdecl("encore_force_refresh")
public func encoreForceRefresh() { encoreObservationChanged() }

#endif

