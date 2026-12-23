import SwiftUI
import TipKit
import UIKit
private struct Hint: Tip {
    var title: Text { Text("Tip") }
    var options: [any TipOption] { Tips.MaxDisplayCount(1) }
}
private struct Listed: Tip {
    var title: Text { Text("Listed tip") }
    var options: [any TipOption] { [Tips.MaxDisplayCount(1)] }
}
@main struct Check {
    @MainActor static func main() async throws {
        try Tips.configure([.displayFrequency(.immediate)])
        try Tips.resetDatastore()
        let item = Hint()
        let view = TipView(item, arrowEdge: .top) { _ in }
        inspect(view)
        item.invalidate(reason: .actionPerformed)
        try Tips.resetDatastore()
        print("SDK TipView initialized and invalidated")
        // The UIKit side: the default datastore, status updates and TipUIView.
        try Tips.configure([.displayFrequency(.immediate), .datastoreLocation(.applicationDefault)])
        defer { try? Tips.resetDatastore() }
        let listed = Listed()
        precondition(listed.options.count == 1)
        var updates = listed.shouldDisplayUpdates.makeAsyncIterator()
        guard await updates.next() == true else { exit(1) }
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        window.isHidden = false
        let tipView = TipUIView(listed) { _ in }
        tipView.imageSize = CGSize(width: 24, height: 24)
        tipView.translatesAutoresizingMaskIntoConstraints = false
        window.addSubview(tipView)
        NSLayoutConstraint.activate([tipView.topAnchor.constraint(equalTo: window.topAnchor),
                                     tipView.leadingAnchor.constraint(equalTo: window.leadingAnchor),
                                     tipView.widthAnchor.constraint(equalToConstant: 300)])
        window.layoutIfNeeded()
        try await Task.sleep(nanoseconds: 500_000_000)
        window.layoutIfNeeded()
        print("TipUIView size", tipView.frame.size)
        guard tipView.frame.height > 40 else { exit(2) }
        listed.invalidate(reason: .tipClosed)
        guard await updates.next() == false else { exit(3) }
        print("SDK status updates and TipUIView passed")
    }
    @MainActor @inline(never) static func inspect<T: View>(_ view: T) {
        withExtendedLifetime(view.body) { precondition(MemoryLayout<T.Body>.size > 0) }
    }
}
