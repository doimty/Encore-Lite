#if ENCORE_MOBILE
import SwiftUI
import UIKit

@_silgen_name("encoreTrackHostingLayout")
private func trackHostingLayout(_ view: UIView)

@_silgen_name("encoreTrackWindow")
private func trackWindow<T>(_ build: () -> T, _ changed: @escaping @Sendable () -> Void) -> T

// Keep the native hosting controller and the scene modifier that SwiftUI
// installs around its erased window content.
private protocol WindowContent {
    func replacingContent(_ view: AnyView) -> Self
}
extension ModifiedContent: WindowContent where Content == AnyView {
    fileprivate func replacingContent(_ view: AnyView) -> Self {
        Self(content: view, modifier: modifier)
    }
}
@MainActor private protocol WindowHost {
    func updateWindow(_ view: AnyView)
}
extension UIHostingController: WindowHost {
    fileprivate func updateWindow(_ view: AnyView) {
        if let base = rootView as? any WindowContent,
           let updated = base.replacingContent(view) as? Content {
            rootView = updated
        }
    }
}

@_silgen_name("encoreObserveWindow")
private func observeWindow<T>(_ build: () -> T, _ changed: @escaping @Sendable () -> Void) -> (T, () -> Void)

private protocol WindowUpdates: AnyObject {
    @MainActor func schedule()
}

@MainActor private var updateKey: UInt8 = 0
@MainActor private func activeRoot() -> UIViewController? {
    let roots = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        .flatMap { $0.windows }.filter { !$0.isHidden && $0.windowLevel == .normal && $0.isKeyWindow }
        .compactMap { $0.rootViewController }
    return roots.count == 1 ? roots.first : nil
}

@_cdecl("encoreWindowChange")
public func encoreWindowChange() {
    DispatchQueue.main.async {
        guard let root = activeRoot(),
              let updates = objc_getAssociatedObject(root, &updateKey) as? any WindowUpdates else { return }
        updates.schedule()
    }
}

private final class LazyWindow<Content: View>: WindowUpdates, @unchecked Sendable {
    let make: () -> Content
    private weak var owner: UIViewController?
    private var editors: HostedEditorObserver?
    private var cancel: (() -> Void)?
    private var generation: UInt = 0
    private var scheduled = false

    init(_ make: @escaping () -> Content) { self.make = make }
    deinit { cancel?() }

    // Initial observation is one-shot. If its first mutation races the
    // key-window transition, keep the update until a real host is attached.
    @MainActor private func attach(attempt: Int = 0) {
        guard let root = activeRoot(), root is any WindowHost,
              root.viewIfLoaded?.window?.rootViewController === root else {
            if attempt < 6 {
                DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(20 << attempt)) { [self] in
                    self.attach(attempt: attempt + 1)
                }
            }
            return
        }
        if attempt > 0 && objc_getAssociatedObject(root, &updateKey) != nil { return }
        owner = root
        trackHostingLayout(root.view)
        editors = HostedEditorObserver(owner: root)
        objc_setAssociatedObject(root, &updateKey, self, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        refresh()
    }

    func render() -> Content {
        trackWindow(make) { [self] in
            DispatchQueue.main.async {
                self.attach()
            }
        }
    }

    @MainActor func schedule() {
        guard !scheduled else { return }
        scheduled = true
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(60)) { [weak self] in
            self?.scheduled = false
            self?.refresh()
        }
    }

    @MainActor private func refresh() {
        guard let root = owner, root.viewIfLoaded?.window?.rootViewController === root,
              objc_getAssociatedObject(root, &updateKey) as? LazyWindow === self else { return }
        generation &+= 1
        let revision = generation
        cancel?()
        let (content, stop) = observeWindow(make) { [weak self] in
            DispatchQueue.main.async {
                guard let self, self.generation == revision else { return }
                self.schedule()
            }
        }
        cancel = stop
        if let host = root as? UIHostingController<Content> {
            host.rootView = content
        } else if let host = root as? any WindowHost {
            host.updateWindow(AnyView(content))
        }
        editors?.resample()
    }
}

func trackedBuilder<Content: View>(_ build: @escaping () -> Content) -> () -> Content {
    DispatchQueue.main.async { _ = HostedInputObserver.shared }
    return { LazyWindow(build).render() }
}
#endif
