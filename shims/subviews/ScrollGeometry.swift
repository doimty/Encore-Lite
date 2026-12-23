import SwiftUI
import UIKit

// SwiftUI 18 exposes the scroll view's geometry as a value. Non-frozen
// layout lets the client obtain the size and alignment from this module.
public struct ScrollGeometry: Equatable {
    public let contentOffset: CGPoint
    public let contentSize: CGSize
    private let insets: EdgeInsets
    public let containerSize: CGSize
    public var contentInsets: EdgeInsets {
        @_silgen_name("$s7SwiftUI14ScrollGeometryV13contentInsetsAA04EdgeF0Vvg")
        get { insets }
    }
    public var visibleRect: CGRect {
        CGRect(origin: contentOffset, size: containerSize).intersection(CGRect(origin: .zero, size: contentSize))
    }
    @MainActor init(_ scroll: UIScrollView) {
        let inset = scroll.adjustedContentInset
        contentOffset = scroll.contentOffset
        containerSize = scroll.bounds.size
        contentSize = scroll.contentSize
        let rtl = scroll.effectiveUserInterfaceLayoutDirection == .rightToLeft
        insets = EdgeInsets(top: inset.top, leading: rtl ? inset.right : inset.left,
                            bottom: inset.bottom, trailing: rtl ? inset.left : inset.right)
    }
}

@frozen public enum ScrollPhase: Equatable {
    case idle, tracking, interacting, decelerating, animating
    public static func ==(lhs: Self, rhs: Self) -> Bool {
        switch (lhs, rhs) {
        case (.idle, .idle), (.tracking, .tracking), (.interacting, .interacting),
             (.decelerating, .decelerating), (.animating, .animating): return true
        default: return false
        }
    }
}
public struct ScrollPhaseChangeContext {
    public let geometry: ScrollGeometry
}

// A passive background probe observes only scroll geometry. It never replaces
// the scroll view's delegate or takes part in hit testing.
final class ScrollProbe: UIView {
    weak var scroll: UIScrollView?
    var handle: ((UIScrollView) -> Void)?
    private var observations: [NSKeyValueObservation] = []
    private var pending = false
    private var retry: DispatchWorkItem?
    private var attempts = 0
    private var provisional = false
    private var visibilityChanged = false

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil {
            retry?.cancel()
            retry = nil
            attempts = 0
            observations.removeAll()
            scroll = nil
        } else { requestSample() }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        requestSample()
    }

    func requestSample() {
        guard !pending, window != nil else { return }
        pending = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.pending = false
            guard self.window != nil else { return }
            if self.scroll == nil || self.scroll?.window !== self.window {
                self.observations.removeAll()
                self.scroll = nil
                self.attach()
            } else if self.visibilityChanged {
                self.attach()
            }
            self.visibilityChanged = false
            if let scroll = self.scroll {
                self.handle?(scroll)
            }
            if self.scroll == nil || self.provisional {
                self.retryAttachment()
            } else {
                self.retry?.cancel()
                self.retry = nil
                self.attempts = 0
            }
        }
    }

    // UIKit may install the backing scroll view after SwiftUI has
    // finished laying out the probe. No geometry observation exists yet
    // to wake us up. Limit the search to six retries per attachment.
    private func retryAttachment() {
        guard retry == nil, attempts < 6 else { return }
        let delay = 32 << attempts
        attempts += 1
        let item = DispatchWorkItem { [weak self] in
            guard let self, self.window != nil else { return }
            self.retry = nil
            // A faded sibling can stay attached while the foreground
            // list is installed. Recheck on this bounded timer only.
            if self.provisional { self.attach() }
            self.requestSample()
        }
        retry = item
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(delay), execute: item)
    }

    private func attach() {
        var parent = superview
        var best: UIScrollView?
        var bestArea: CGFloat = 0
        var bestVisible = false
        var host: UIView?
        let region = convert(bounds, to: nil)
        // A full-window background can be larger than the foreground
        // list, even while a parent has faded it out. Keep transparent
        // sources eligible when they are the only match: initial geometry
        // can itself be what allows the content to become visible.
        func consider(_ view: UIView, visible: Bool) {
            guard !view.isHidden, view !== self else { return }
            let drawn = visible && view.alpha > 0
            if let candidate = view as? UIScrollView, !(candidate is UITextView) {
                let intersection = region.intersection(candidate.convert(candidate.bounds, to: nil))
                let area = intersection.width * intersection.height
                if area > 0 && (drawn == bestVisible ? area > bestArea : drawn) {
                    bestArea = area
                    bestVisible = drawn
                    best = candidate
                }
                return
            }
            for child in view.subviews { consider(child, visible: drawn) }
        }
        while let view = parent {
            if let owner = view as? UIScrollView { best = owner; bestVisible = true; break }
            if String(describing: type(of: view)).hasPrefix("_UIHostingView") {
                host = view
                for child in view.subviews { consider(child, visible: true) }
                break
            }
            parent = view.superview
        }
        provisional = best != nil && !bestVisible
        guard let best else {
            observations.removeAll()
            scroll = nil
            return
        }
        guard best !== scroll else { return }
        scroll = best
        observations = [
            best.observe(\.contentOffset) { [weak self] _,_ in DispatchQueue.main.async { self?.requestSample() } },
            best.observe(\.contentSize) { [weak self] _,_ in DispatchQueue.main.async { self?.requestSample() } },
            best.observe(\.bounds) { [weak self] _,_ in DispatchQueue.main.async { self?.requestSample() } },
            best.observe(\.contentInset) { [weak self] _,_ in DispatchQueue.main.async { self?.requestSample() } }
        ]
        // During a cross-fade the old list can stay in the window without
        // sending another layout or offset change. Observe only the path
        // that won the sibling search. An enclosing scroll always owns its
        // probe, regardless of its ancestors' opacity.
        guard let host else { return }
        var current: UIView? = best
        while let node = current, node !== host {
            observations.append(node.observe(\.alpha) { [weak self] _, _ in
                self?.recheckVisibility()
            })
            observations.append(node.observe(\.isHidden) { [weak self] _, _ in
                self?.recheckVisibility()
            })
            current = node.superview
        }
    }

    private nonisolated func recheckVisibility() {
        DispatchQueue.main.async { [weak self] in
            self?.visibilityChanged = true
            self?.requestSample()
        }
    }
}

struct GeometryProbe<Value: Equatable>: UIViewRepresentable {
    let transform: (UIScrollView) -> Value
    let action: (Value, Value, UIScrollView) -> Void
    var deliverInitial = false
    final class Coordinator {
        weak var source: UIScrollView?
        var previous: Value?
        var endCheck: DispatchWorkItem?
    }
    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeUIView(context: Context) -> ScrollProbe {
        let view = ScrollProbe()
        view.isUserInteractionEnabled = false
        return view
    }
    func updateUIView(_ view: ScrollProbe, context: Context) {
        let state = context.coordinator
        view.handle = { [weak view] scroll in
            let value = transform(scroll)
            let old = state.source === scroll ? state.previous : nil
            state.source = scroll
            state.previous = .some(value)
            if let old {
                if old != value { action(old, value, scroll) }
            } else if deliverInitial {
                // The scroll view can already have its final size when
                // the background probe first enters the window.
                action(value, value, scroll)
            }
            if Value.self == ScrollPhase.self {
                state.endCheck?.cancel()
                if scroll.isDragging || scroll.isDecelerating || scroll.isTracking {
                    let item = DispatchWorkItem { [weak view] in view?.requestSample() }
                    state.endCheck = item
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.12, execute: item)
                }
            }
        }
        view.requestSample()
    }
}

@MainActor func phase(_ scroll: UIScrollView) -> ScrollPhase {
    if scroll.isDragging { return .interacting }
    if scroll.isTracking { return .tracking }
    if scroll.isDecelerating { return .decelerating }
    if let layer = scroll.layer.presentation(), layer.bounds.origin != scroll.bounds.origin { return .animating }
    return .idle
}
