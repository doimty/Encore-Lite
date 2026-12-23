import UIKit
import SwiftUI

private struct Sample: View {
    let height: CGFloat
    var body: some View {
        ScrollView {
            Color.blue.frame(width: 120, height: height)
        }.defaultScrollAnchor(.bottom)
    }
}

private struct GrowingSample: View {
    let height: CGFloat
    var body: some View {
        ScrollView {
            Color.blue.frame(width: 120, height: height)
        }.defaultScrollAnchor(.bottom, for: .sizeChanges)
    }
}

private struct ShortSample: View {
    let anchor: UnitPoint?
    var body: some View {
        ScrollView {
            Color.blue.frame(width: 120, height: 120)
        }.defaultScrollAnchor(anchor, for: .alignment)
    }
}

@main struct ScrollAnchors {
    @MainActor static func main() {
        func find(_ view: UIView) -> UIScrollView? {
            if let scroll = view as? UIScrollView { return scroll }
            return view.subviews.lazy.compactMap { find($0) }.first
        }
        func settle(_ host: UIViewController) {
            host.view.setNeedsLayout()
            host.view.layoutIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.25))
        }
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        let host = UIHostingController(rootView: Sample(height: 1200))
        window.rootViewController = host
        window.isHidden = false
        settle(host)
        guard let scroll = find(host.view) else { exit(1) }
        func bottom() -> CGFloat {
            scroll.contentSize.height + scroll.adjustedContentInset.bottom - scroll.bounds.height
        }
        func verify(_ name: String, _ expected: CGFloat) {
            let actual = scroll.contentOffset.y
            print(name, actual, "expected", expected)
            guard abs(actual - expected) < 1 else { exit(2) }
        }
        verify("Initial bottom", bottom())
        host.rootView = Sample(height: 1450)
        settle(host)
        verify("Following bottom", bottom())
        scroll.contentOffset.y = 135
        settle(host)
        host.rootView = Sample(height: 1650)
        settle(host)
        verify("Preserved user position", 135)
        let centered = UIHostingController(rootView: ScrollView {
            Color.blue.frame(width: 120, height: 1300)
        }.defaultScrollAnchor(.center, for: .initialOffset))
        window.rootViewController = centered
        settle(centered)
        guard let middle = find(centered.view) else { exit(3) }
        let expected = (middle.contentSize.height - middle.bounds.height +
            middle.adjustedContentInset.bottom - middle.adjustedContentInset.top) / 2
        print("Initial center", middle.contentOffset.y, "expected", expected)
        guard abs(middle.contentOffset.y - expected) < 1 else { exit(4) }
        let short = UIHostingController(rootView: ShortSample(anchor: nil))
        window.rootViewController = short
        settle(short)
        guard let small = find(short.view) else { exit(5) }
        let original = small.contentInset
        let origin = small.contentOffset.y
        let room = small.bounds.height - small.adjustedContentInset.top -
            small.adjustedContentInset.bottom - small.contentSize.height
        short.rootView = ShortSample(anchor: .bottom)
        settle(short)
        print("Short alignment", small.contentOffset.y, "expected", origin - room)
        guard room > 0, abs(small.contentOffset.y - origin + room) < 1 else { exit(6) }
        short.rootView = ShortSample(anchor: nil)
        settle(short)
        print("Reset alignment", small.contentOffset.y, "expected", origin)
        guard small.contentInset == original, abs(small.contentOffset.y - origin) < 1 else { exit(7) }
        let growing = UIHostingController(rootView: GrowingSample(height: 950))
        window.rootViewController = growing
        settle(growing)
        guard let changing = find(growing.view) else { exit(8) }
        let initial = changing.contentOffset.y
        guard abs(initial + changing.adjustedContentInset.top) < 1 else { exit(9) }
        changing.contentOffset.y = changing.contentSize.height + changing.adjustedContentInset.bottom - changing.bounds.height
        settle(growing)
        growing.rootView = GrowingSample(height: 1100)
        settle(growing)
        let end = changing.contentSize.height + changing.adjustedContentInset.bottom - changing.bounds.height
        print("Size-only anchor", initial, changing.contentOffset.y, "expected end", end)
        guard abs(changing.contentOffset.y - end) < 1 else { exit(10) }
        withExtendedLifetime(window) {}
    }
}
