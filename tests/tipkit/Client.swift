import UIKit
import SwiftUI
import TipPredicates
import TipKit

private typealias Expr = TipPredicates.PredicateExpressions

private struct Sample: Tip {
    let event: Tips.Event<Tips.EmptyDonation>
    let enabled: Tips.Parameter<Bool>
    var title: Text { Text("Welcome") }
    var options: [any TipOption] { [Tips.MaxDisplayCount(1)] }
    var rules: [Tips.Rule] {
        [
            Tips.Rule(enabled) { variable in variable },
            Tips.Rule(event) { variable in
                let donations = Expr.KeyPath(root: variable, keyPath: \.donations)
                let count = Expr.KeyPath(root: donations, keyPath: \.count)
                return Expr.Comparison(lhs: count, rhs: Expr.Value(0), op: .greaterThan)
            }
        ]
    }
}

@main struct Client {
    @MainActor static func main() async throws {
        try Tips.configure([.displayFrequency(.immediate)])
        try Tips.resetDatastore()
        defer { try? Tips.resetDatastore() }
        let event = Tips.Event(id: "test")
        var enabled = Tips.Parameter(Sample.self, "enabled", false)
        let tip = Sample(event: event, enabled: enabled)
        guard !tip.shouldDisplay else { exit(1) }
        enabled.wrappedValue = true
        guard !tip.shouldDisplay else { exit(2) }
        await event.donate()
        guard tip.shouldDisplay, event.donations.count == 1 else { exit(3) }
        print("Tip rules observed parameter and event changes")
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        let host = UIHostingController(rootView: TipView(tip))
        window.rootViewController = host
        window.isHidden = false
        host.view.layoutIfNeeded()
        try await Task.sleep(nanoseconds: 300_000_000)
        let size = host.sizeThatFits(in: window.bounds.size)
        print("Mounted tip size", size)
        guard !tip.shouldDisplay, size.height > 1 else { exit(4) }
        tip.invalidate(reason: .actionPerformed)
        try await Task.sleep(nanoseconds: 300_000_000)
        let hidden = host.sizeThatFits(in: window.bounds.size)
        print("Invalidated tip size", hidden)
        guard hidden.height < size.height else { exit(5) }
        Tips.showAllTipsForTesting()
        guard tip.shouldDisplay else { exit(6) }
        try Tips.resetDatastore()
        guard !tip.shouldDisplay, event.donations.isEmpty, !enabled.wrappedValue else { exit(7) }
        var calls = 0
        let action = Tips.Action(id: "click", title: "Continue") { calls += 1 }.with(index: 4)
        action.handler()
        guard action.index == 4, action.id == "click", calls == 1 else { exit(8) }
        withExtendedLifetime(window) {}
        print("Tip count, invalidation, action and reset passed")
    }
}
