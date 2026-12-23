import UIKit
import SwiftUI

@main struct ScrollUpdates {
    @MainActor static func main() {
        var samples: [CGFloat] = []
        let content = ScrollView {
            Color.red.frame(width: 120, height: 1200)
        }.onScrollGeometryChange(for: CGFloat.self, of: { $0.contentOffset.y }) { _, new in
            samples.append(new)
        }
        let host = UIHostingController(rootView: content)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        window.rootViewController = host
        window.isHidden = false
        // UIKit can defer layout while another application is launching.
        // Wait for the requested value, then observe a quiet interval so
        // duplicate deliveries are still counted.
        func render(until ready: () -> Bool = { true }) {
            host.view.setNeedsLayout()
            host.view.layoutIfNeeded()
            let deadline = ProcessInfo.processInfo.systemUptime + 2
            while !ready() && ProcessInfo.processInfo.systemUptime < deadline {
                RunLoop.main.run(until: Date().addingTimeInterval(0.01))
            }
            RunLoop.main.run(until: Date().addingTimeInterval(0.25))
        }
        func findScroll(_ view: UIView) -> UIScrollView? {
            if let scroll = view as? UIScrollView { return scroll }
            for child in view.subviews {
                if let found = findScroll(child) { return found }
            }
            return nil
        }
        render { !samples.isEmpty }
        guard let scroll = findScroll(host.view), samples.last == scroll.contentOffset.y else {
            print("Missing initial sample", samples)
            exit(1)
        }
        let count = samples.count
        render()
        guard samples.count == count else {
            print("Unexpected sample during unchanged layout", samples, scroll.contentOffset)
            exit(1)
        }
        scroll.contentOffset = CGPoint(x: 0, y: 88)
        render { samples.last == 88 }
        print("Scroll offsets", samples)
        guard samples.last == 88 && samples.count == count + 1 else {
            print("Unexpected delivery after scroll", scroll.contentOffset, "initial count", count)
            exit(1)
        }
        // Some containers create their scroll view only after the first
        // layout, without rebuilding the surrounding SwiftUI hierarchy.
        var late: [CGFloat] = []
        let lateContent = Color.red
            .onScrollGeometryChange(for: CGFloat.self, of: { $0.contentOffset.y }) { _, new in
                late.append(new)
            }
        let lateHost = UIHostingController(rootView: lateContent)
        window.rootViewController = lateHost
        lateHost.view.layoutIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.14))
        let added = UIScrollView(frame: lateHost.view.bounds)
        added.contentSize = CGSize(width: 100, height: 1200)
        added.contentInsetAdjustmentBehavior = .never
        added.contentOffset.y = 77
        lateHost.view.addSubview(added)
        RunLoop.main.run(until: Date().addingTimeInterval(1))
        print("Late scroll", late, "size", added.bounds.size)
        guard late == [77] else { exit(3) }
        added.contentOffset.y = 104
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        guard late == [77, 104] else { exit(4) }
        window.rootViewController = nil
        added.contentOffset.y = 129
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        print("Late scroll after removal", late)
        guard late == [77, 104] else { exit(5) }
        // A full-window but transparent sibling should not win over
        // the visible content. Its own alpha can be one inside a faded parent.
        var overlap: [CGFloat] = []
        let competing = UIHostingController(rootView: Color.clear
            .onScrollGeometryChange(for: CGFloat.self, of: { $0.contentOffset.y }) { _, new in
                overlap.append(new)
            })
        window.rootViewController = competing
        competing.view.layoutIfNeeded()
        let faded = UIView(frame: competing.view.bounds)
        faded.alpha = 0
        func addScroll(_ parent: UIView, height: CGFloat, offset: CGFloat) -> UIScrollView {
            let list = UIScrollView(frame: CGRect(x: 0, y: 0, width: parent.bounds.width, height: height))
            list.contentInsetAdjustmentBehavior = .never
            list.contentSize = CGSize(width: 320, height: 1300)
            list.contentOffset.y = offset
            parent.addSubview(list)
            return list
        }
        competing.view.addSubview(faded)
        let background = addScroll(faded, height: 480, offset: 191)
        let foreground = addScroll(competing.view, height: 390, offset: 41)
        RunLoop.main.run(until: Date().addingTimeInterval(0.35))
        background.contentOffset.y = 192
        foreground.contentOffset.y = 42
        RunLoop.main.run(until: Date().addingTimeInterval(0.35))
        print("Overlapping scroll views", overlap)
        guard overlap == [41, 42] else { exit(6) }
        // The only matched list must still get geometry during a fade.
        foreground.removeFromSuperview()
        foreground.contentOffset.y = 43
        RunLoop.main.run(until: Date().addingTimeInterval(0.35))
        print("Only transparent scroll remains", overlap)
        guard overlap == [41, 42, 192] else { exit(7) }
        // A replacement list can appear after the first one was removed.
        // The fallback remains in the window and emits no further updates.
        let replacement = addScroll(competing.view, height: 390, offset: 61)
        RunLoop.main.run(until: Date().addingTimeInterval(1))
        print("Replacement visible scroll", overlap)
        guard overlap == [41, 42, 192, 61] else { exit(8) }
        background.contentOffset.y = 193
        replacement.contentOffset.y = 62
        RunLoop.main.run(until: Date().addingTimeInterval(0.35))
        guard overlap == [41, 42, 192, 61, 62] else { exit(9) }
        // Both lists remain attached during a transition. The old list
        // becomes transparent and stops emitting geometry updates.
        faded.alpha = 1
        replacement.alpha = 0
        RunLoop.main.run(until: Date().addingTimeInterval(0.35))
        print("Cross-fade with both lists attached", overlap)
        guard overlap == [41, 42, 192, 61, 62, 193] else { exit(10) }
        replacement.contentOffset.y = 63
        background.contentOffset.y = 194
        RunLoop.main.run(until: Date().addingTimeInterval(0.25))
        guard overlap.last == 194, !overlap.contains(63) else { exit(11) }
        faded.isHidden = true
        replacement.alpha = 1
        RunLoop.main.run(until: Date().addingTimeInterval(0.35))
        print("Hidden parent with replacement", overlap)
        guard overlap == [41, 42, 192, 61, 62, 193, 194, 63] else { exit(12) }
        withExtendedLifetime(window) {}
    }
}
