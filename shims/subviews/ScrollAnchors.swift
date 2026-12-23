import UIKit
import SwiftUI

// Sample the native scroll view after layout. Never replace the delegate,
// interrupt a gesture or undo an explicit programmatic scroll.
struct ScrollAnchorProbe: UIViewRepresentable {
    let anchor: UnitPoint?
    let role: ScrollAnchorRole?

    final class Coordinator {
        weak var source: UIScrollView?
        private var previous: CGRect?
        private var added = CGPoint.zero

        func reset() {
            if let source, added != .zero {
                var inset = source.contentInset
                inset.left -= added.x
                inset.top -= added.y
                source.contentInset = inset
            }
            added = .zero
            previous = nil
            source = nil
        }

        func apply(_ scroll: UIScrollView, anchor: UnitPoint?, role: ScrollAnchorRole?) {
            guard let anchor, anchor.x.isFinite, anchor.y.isFinite else { reset(); return }
            guard !scroll.bounds.isEmpty, !scroll.contentSize.equalTo(.zero),
                  !scroll.isTracking, !scroll.isDragging, !scroll.isDecelerating,
                  scroll.zoomScale == 1 else { return }
            if source !== scroll {
                reset()
                source = scroll
            }
            let rtl = scroll.effectiveUserInterfaceLayoutDirection == .rightToLeft
            let x = min(1, max(0, rtl ? 1 - anchor.x : anchor.x))
            let y = min(1, max(0, anchor.y))
            let inset = scroll.adjustedContentInset
            let start = CGPoint(x: added.x - inset.left, y: added.y - inset.top)
            let dx = scroll.contentSize.width + inset.right - scroll.bounds.width - start.x
            let dy = scroll.contentSize.height + inset.bottom - scroll.bounds.height - start.y
            let range = CGRect(origin: start, size: CGSize(width: max(0, dx), height: max(0, dy)))
            let old = previous
            previous = range
            let offset = scroll.contentOffset
            // When the content fits, the extra leading inset represents
            // the unused space before the requested alignment point.
            let extra = role == nil || role == .alignment
                ? CGPoint(x: max(0, -dx) * x, y: max(0, -dy) * y) : .zero
            let prior = added
            if extra != prior {
                var raw = scroll.contentInset
                raw.left += extra.x - prior.x
                raw.top += extra.y - prior.y
                added = extra
                scroll.contentInset = raw
            }
            guard old != range || extra != prior else { return }
            func position(_ current: CGFloat, _ fraction: CGFloat, _ origin: CGFloat,
                          _ span: CGFloat, _ before: CGFloat?, _ length: CGFloat?,
                          _ padding: CGFloat, _ priorPadding: CGFloat) -> CGFloat {
                if padding > 0 || priorPadding > 0 && span == 0 { return origin - padding }
                if let before, let length {
                    guard role == nil || role == .sizeChanges,
                          abs(current - (before + length * fraction - priorPadding)) < 1 else {
                        return current
                    }
                } else {
                    guard role == nil || role == .initialOffset,
                          abs(current - origin) < 1 || abs(current - origin - span) < 1 else {
                        return current
                    }
                }
                return origin + span * fraction
            }
            let target = CGPoint(
                x: position(offset.x, x, start.x, range.width, old?.minX, old?.width, extra.x, prior.x),
                y: position(offset.y, y, start.y, range.height, old?.minY, old?.height, extra.y, prior.y))
            if scroll.contentOffset != target { scroll.setContentOffset(target, animated: false) }
        }
    }
    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeUIView(context: Context) -> ScrollProbe {
        let probe = ScrollProbe()
        probe.isUserInteractionEnabled = false
        return probe
    }
    func updateUIView(_ view: ScrollProbe, context: Context) {
        let state = context.coordinator
        view.handle = { [anchor, role] scroll in state.apply(scroll, anchor: anchor, role: role) }
        view.requestSample()
    }
    static func dismantleUIView(_ view: ScrollProbe, coordinator: Coordinator) {
        view.handle = nil
        coordinator.reset()
    }
}
