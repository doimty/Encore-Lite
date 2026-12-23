import SwiftUI
import Combine

public protocol TipOption: Sendable {}

extension Tips {
    public struct MaxDisplayCount: TipOption {
        let count: Int
        public init(_ count: Int) { self.count = count }
    }
    struct OptionList: TipOption { let items: [any TipOption] }
    @resultBuilder public struct OptionsBuilder {
        public static func buildExpression<T: TipOption>(_ options: [T]) -> some TipOption { OptionList(items: options) }
        public static func buildBlock() -> [any TipOption] { [] }
        public static func buildExpression<T: TipOption>(_ option: T) -> some TipOption { option }
        public static func buildPartialBlock<T: TipOption>(first: T) -> some TipOption { first }
        public static func buildFinalResult<T: TipOption>(_ value: T) -> [any TipOption] { (value as? OptionList)?.items ?? [value] }
    }
    public struct Action: Identifiable {
        public let id: String
        public private(set) var index: Int?
        public let title: String
        public let handler: () -> Void
        public init<S: StringProtocol>(id: String? = nil, title: S, perform: @escaping () -> Void = {}) {
            self.id = id ?? String(title)
            self.title = String(title)
            handler = perform
        }
        public func with(index: Int) -> Action {
            var copy = self
            copy.index = index
            return copy
        }
    }
}

public protocol Tip: Identifiable, Sendable {
    var id: String { get }
    var title: Text { get }
    var message: Text? { get }
    var image: Image? { get }
    var actions: [Tips.Action] { get }
    var rules: [Tips.Rule] { get }
    var options: [any TipOption] { get }
}

extension Tip {
    public var id: String { String(reflecting: Self.self) }
    public var message: Text? { nil }
    public var image: Image? { nil }
    public var actions: [Tips.Action] { [] }
    public var rules: [Tips.Rule] { [] }
    public var options: [any TipOption] { [] }

    public func invalidate(reason: Tips.InvalidationReason) {
        Store.update("invalid." + id, default: false) { $0 = true }
    }

    fileprivate var valid: Bool {
        Store.locked { Store.testing } || (!Store.read("invalid." + id, default: false)
            && rules.allSatisfy { $0.isSatisfied })
    }

    public var shouldDisplay: Bool {
        if Store.locked({ Store.testing }) { return true }
        guard valid else { return false }
        let count = Store.read("count." + id, default: 0)
        if options.compactMap({ $0 as? Tips.MaxDisplayCount }).contains(where: { $0.count <= count }) { return false }
        let last = Store.read("last", default: Date.distantPast)
        return Date().timeIntervalSince(last) >= Store.locked { Store.interval }
    }

    private var status: Tips.Status {
        if Store.locked({ Store.testing }) { return .available }
        if Store.read("invalid." + id, default: false) { return .invalidated(.tipClosed) }
        let count = Store.read("count." + id, default: 0)
        if options.compactMap({ $0 as? Tips.MaxDisplayCount }).contains(where: { $0.count <= count }) { return .invalidated(.displayCountExceeded) }
        return shouldDisplay ? .available : .pending
    }
    /// The status now and whenever it changes. A tip on screen stays available until it is invalidated or its rules fail:
    /// being displayed counts against its own frequency and count.
    public var statusUpdates: AsyncStream<Tips.Status> {
        AsyncStream { continuation in
            var last: Tips.Status?
            let update = {
                let now = last == .available && valid ? .available : status
                guard now != last else { return }
                last = now
                continuation.yield(now)
            }
            let token = NotificationCenter.default.addObserver(forName: Store.changed, object: nil, queue: .main) { _ in update() }
            continuation.onTermination = { _ in NotificationCenter.default.removeObserver(token) }
            DispatchQueue.main.async(execute: update)
        }
    }
    public var shouldDisplayUpdates: AsyncMapSequence<AsyncStream<Tips.Status>, Bool> { statusUpdates.map { $0 == .available } }

    fileprivate func displayed() {
        Store.update("count." + id, default: 0) { $0 += 1 }
        Store.update("last", default: Date.distantPast) { $0 = Date() }
    }
}

public struct TipView<Content: Tip>: View {
    let tip: Content
    let action: (Tips.Action) -> Void
    var imageSize: CGSize?
    private var visibleState = SwiftUI.State(initialValue: false)
    private var visible: Bool {
        get { visibleState.wrappedValue }
        nonmutating set { visibleState.wrappedValue = newValue }
    }
    public init(_ tip: Content, arrowEdge: Edge? = nil, action: @escaping (Tips.Action) -> Void = { _ in }) {
        self.tip = tip
        self.action = action
    }
    public var body: some View {
        VStack(alignment: .leading) {
            if visible {
                HStack {
                    if let size = imageSize { tip.image?.resizable().scaledToFit().frame(width: size.width, height: size.height) } else { tip.image }
                    tip.title.font(.headline)
                    Spacer()
                    Button { tip.invalidate(reason: .tipClosed) } label: { Image(systemName: "xmark") }
                        .accessibilityLabel("Dismiss tip")
                }
                tip.message
                ForEach(tip.actions) { item in
                    Button(item.title) {
                        item.handler()
                        action(item)
                    }
                }
            }
        }
        .onAppear { update() }
        .onDisappear { visible = false }
        .onReceive(NotificationCenter.default.publisher(for: Store.changed)) { _ in update() }
    }
    private func update() {
        if visible { visible = tip.valid }
        else if tip.shouldDisplay {
            visible = true
            tip.displayed()
        }
    }
}

private struct TipPresentation<T: Tip>: ViewModifier {
    let tip: T
    let edge: Edge
    let action: (Tips.Action) -> Void
    private var presentedState = SwiftUI.State(initialValue: false)
    private var presented: Bool {
        get { presentedState.wrappedValue }
        nonmutating set { presentedState.wrappedValue = newValue }
    }
    func body(content: Content) -> some View {
        content.onAppear { presented = tip.shouldDisplay }
            .onReceive(NotificationCenter.default.publisher(for: Store.changed)) { _ in
                presented = presented ? tip.valid : tip.shouldDisplay
            }
            .popover(isPresented: presentedState.projectedValue, arrowEdge: edge) {
                TipView(tip, arrowEdge: edge, action: action).padding()
            }
    }
}
extension View {
    public func popoverTip<T: Tip>(_ tip: T, arrowEdge: Edge = .top,
                                  action: @escaping (Tips.Action) -> Void = { _ in }) -> some View {
        modifier(TipPresentation(tip: tip, edge: arrowEdge, action: action))
    }
}
