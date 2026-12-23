import SwiftUI
import UIKit

@main struct ScrollVisibility {
    @MainActor static func main() {
        var events: [Bool] = []
        let content = ScrollView {
            VStack(spacing: 0) {
                Color.clear.frame(height: 200)
                Color.red.frame(height: 100)
                    .onScrollVisibilityChange(threshold: 0.5) { events.append($0) }
                Color.clear.frame(height: 500)
            }
        }.frame(width: 200, height: 150)
        let host = UIHostingController(rootView: content)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 600))
        window.rootViewController = host
        window.isHidden = false
        func render() {
            host.view.setNeedsLayout()
            host.view.layoutIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        }
        func find(_ view: UIView) -> UIScrollView? {
            if let scroll = view as? UIScrollView { return scroll }
            return view.subviews.lazy.compactMap { find($0) }.first
        }
        render()
        guard let scroll = find(host.view) else { print("No scroll view"); exit(1) }
        let start = scroll.contentOffset.y
        var history = [events]
        for offset in [80, 100, 170, 280, 0] {
            scroll.contentOffset.y = start + CGFloat(offset)
            render()
            history.append(events)
        }
        print("Scroll viewport", scroll.bounds.size, "visibility", history)
        guard history == [[], [], [true], [true], [true, false], [true, false]] else { exit(1) }
        scroll.contentOffset.y = start + 150
        render()
        window.rootViewController = nil
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        print("Visibility after detaching", events)
        guard events == [true, false, true, false] else { exit(1) }
        withExtendedLifetime(window) {}
    }
}
