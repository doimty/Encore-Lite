import SwiftUI
import UIKit

// The gallery's centered source labels can grow across the side controls
// on narrow iOS 16 displays. Move only those labels, retaining the original
// buttons and paging gestures. Recalculate when the paging view settles.
struct GalleryHeaderProbe: UIViewRepresentable {
    func makeUIView(context: Context) -> HeaderProbeView {
        let probe = HeaderProbeView()
        probe.isUserInteractionEnabled = false
        return probe
    }
    func updateUIView(_ uiView: HeaderProbeView, context: Context) { uiView.schedule() }
}

final class HeaderProbeView: UIView {
    private weak var pager: UIScrollView?
    private var observation: NSKeyValueObservation?
    private var pending: DispatchWorkItem?

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil {
            pending?.cancel()
            observation = nil
            pager = nil
        } else {
            schedule()
            for delay in [0.6, 1.1, 1.9] {
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in self?.adjust() }
            }
        }
    }
    func schedule() {
        pending?.cancel()
        let item = DispatchWorkItem { @MainActor [weak self] in self?.adjust() }
        pending = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: item)
    }
    private func findHeader(in view: UIView) -> UIView? {
        if let paging = view as? UIScrollView, String(describing: type(of: view)) == "PagingCollectionView",
           let header = paging.superview?.superview,
           header.subviews.contains(where: { String(describing: type(of: $0)) == "CGDrawingView" }) {
            if pager !== paging {
                pager = paging
                observation = paging.observe(\.contentOffset) { [weak self] _,_ in
                    DispatchQueue.main.async { self?.schedule() }
                }
            }
            return header
        }
        for child in view.subviews.reversed() where !child.isHidden {
            if let found = findHeader(in: child) { return found }
        }
        return nil
    }
    private func adjust() {
        guard let window, let header = findHeader(in: window) else { return }
        let buttons = header.subviews.filter {
            String(describing: type(of: $0)) == "_UIShapeHitTestingView" &&
            $0.bounds.height >= 40 && $0.bounds.height <= 52 && $0.frame.midY < 120
        }.sorted { $0.frame.midX < $1.frame.midX }
        guard buttons.count >= 2, let start = buttons.first,
              start.frame.midX < header.bounds.midX, buttons[1].frame.midX > header.bounds.midX else { return }
        let left = start.frame.maxX + 6, right = buttons[1].frame.minX - 6
        let top = start.frame.minY, bottom = start.frame.maxY
        guard right - left > 90 else { return }
        let labels = header.subviews.filter {
            String(describing: type(of: $0)) == "CGDrawingView" && $0.bounds.height <= 27 &&
            $0.frame.midY >= top && $0.frame.midY < bottom && abs($0.frame.midX - header.bounds.midX) < 22
        }.sorted { $0.frame.midY < $1.frame.midY }
        guard let title = labels.first else { return }
        let icon = header.subviews.first {
            String(describing: type(of: $0)) == "_UIGraphicsView" && $0.bounds.width <= 18 &&
            abs($0.frame.midY - title.frame.midY) < 10 && $0.frame.midX > left && $0.frame.midX < title.frame.midX
        }
        let pair = [title, icon].compactMap { $0 }
        let width = title.bounds.width + (icon == nil ? 0 : 22)
        let scale = min(1, (right - left) / max(width, 1))
        let center = (left + right) / 2
        // Apply additive presentation offsets. Changing a SwiftUI-owned
        // view's actual frame changes how SwiftUI measures the next page.
        func show(_ view: UIView, dx: CGFloat, dy: CGFloat, scale: CGFloat = 1) {
            let t = CATransform3DScale(CATransform3DMakeTranslation(dx, dy, 0), scale, scale, 1)
            let position = CABasicAnimation(keyPath: "transform")
            position.fromValue = NSValue(caTransform3D: t)
            position.toValue = position.fromValue
            position.isAdditive = true
            position.duration = 0.001
            position.fillMode = .forwards
            position.isRemovedOnCompletion = false
            view.layer.add(position, forKey: "encoreGalleryPlacement")
        }
        for part in pair {
            let anchor = part.frame.minX + part.layer.anchorPoint.x * part.bounds.width
            let dx = center + (anchor - header.bounds.midX) * scale - anchor
            show(part, dx: dx, dy: start.frame.midY - part.frame.midY, scale: scale)
        }
        if labels.count == 2 {
            let caption = labels[1]
            show(caption, dx: 0, dy: bottom + 14 - caption.frame.midY)
        }
    }
}
