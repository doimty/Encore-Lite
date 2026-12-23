import UIKit

// The command-line test has no window server connection. Simulate the
// collection changes UIKit delivers to the view subtree on a device.
private final class TraitView: UIView {
    private var current = UITraitCollection(userInterfaceStyle: .light)
    override var traitCollection: UITraitCollection { current }

    func setStyle(_ style: UIUserInterfaceStyle) {
        let before = current
        current = UITraitCollection(userInterfaceStyle: style)
        traitCollectionDidChange(before)
    }
}

@main struct TraitChanges {
    @MainActor static func main() {
        let view = TraitView(frame: .zero)
        var changed = 0
        var unrelated = 0
        let style = view.registerForTraitChanges([UITraitUserInterfaceStyle.self]) {
            (sender: UIView, previous: UITraitCollection) in
            precondition(sender === view)
            precondition(previous.userInterfaceStyle != view.traitCollection.userInterfaceStyle)
            changed += 1
        }
        let size = view.registerForTraitChanges([UITraitHorizontalSizeClass.self]) {
            (_: UIView, _: UITraitCollection) in unrelated += 1
        }
        view.setStyle(.dark)
        view.setStyle(.light)
        print("Style notifications", changed, "unrelated", unrelated)
        precondition(changed == 2 && unrelated == 0)
        view.unregisterForTraitChanges(style)
        view.unregisterForTraitChanges(size)
        view.setStyle(.dark)
        precondition(changed == 2 && unrelated == 0)
        print("Style registration, filtering and removal passed")
    }
}
