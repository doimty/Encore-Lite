import SwiftUI
import UIKit

/// The UIKit form of TipView. Apps add it once a tip's status is available and size it with constraints.
@MainActor @preconcurrency public final class TipUIView: UIView {
    private let host: UIHostingController<AnyView>
    private let content: (CGSize?) -> AnyView
    public var imageSize: CGSize = .zero {
        didSet { host.rootView = content(imageSize == .zero ? nil : imageSize) }
    }
    public init<Content: Tip>(_ tip: Content, arrowEdge: Edge? = nil, actionHandler: @escaping (Tips.Action) -> Void = { _ in }) {
        content = { size in
            var view = TipView(tip, arrowEdge: arrowEdge, action: actionHandler)
            view.imageSize = size
            return AnyView(view.padding())
        }
        host = UIHostingController(rootView: content(nil))
        super.init(frame: .zero)
        host.sizingOptions = .intrinsicContentSize
        host.view.backgroundColor = .clear
        host.view.translatesAutoresizingMaskIntoConstraints = false
        addSubview(host.view)
        NSLayoutConstraint.activate([
            host.view.leadingAnchor.constraint(equalTo: leadingAnchor), host.view.trailingAnchor.constraint(equalTo: trailingAnchor),
            host.view.topAnchor.constraint(equalTo: topAnchor), host.view.bottomAnchor.constraint(equalTo: bottomAnchor)])
    }
    public required init?(coder: NSCoder) { nil }
}
