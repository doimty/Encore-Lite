import SwiftUI
import Observation
import UIKit

extension View {
  @_silgen_name("$s7SwiftUI4ViewPAAE19focusEffectDisabledyQrSbF")
  public func encore_focusEffectDisabled(_ disabled: Bool) -> some View {
    return self
  }

  @_silgen_name("$s7SwiftUI4ViewPAAE8onChange2of7initial_Qrqd___Sbyqd___qd__tctSQRd__lF")
  public func encore_onChangeTwo<V: Equatable>(of value: V, initial: Bool, _ action: @escaping (V, V) -> Void) -> some View {
    modifier(EncoreChange(value: value, initial: initial, action: action))
  }

  @_silgen_name("$s7SwiftUI4ViewPAAE8onChange2of7initial_Qrqd___SbyyctSQRd__lF")
  public func encore_onChangeZero<V: Equatable>(of value: V, initial: Bool, _ action: @escaping () -> Void) -> some View {
    modifier(EncoreChange(value: value, initial: initial, action: { _,_ in action() }))
  }

  @available(iOS 17.0, *)
  @_silgen_name("$s7SwiftUI4ViewPAAE11environmentyQrqd__SgRld__C11Observation10ObservableRd__lF")
  public func encore_environment<T: AnyObject & Observable>(_ object: T?) -> some View {
    environment(\EnvironmentValues.[encore: ModelKey<T>()], object)
  }
}

// Scene has its own iOS 16 onChange(of:perform:) implementation. Keep
// the history scoped to the scene, even if it creates multiple windows.
extension Scene {
  @available(iOS 17.0, *)
  @_silgen_name("$s7SwiftUI5ScenePAAE11environmentyQrqd__SgRld__C11Observation10ObservableRd__lF")
  public func encore_sceneEnvironment<T: AnyObject & Observable>(_ object: T?) -> some Scene {
    environment(\EnvironmentValues.[encore: ModelKey<T>()], object)
  }

  @_silgen_name("$s7SwiftUI5ScenePAAE8onChange2of7initial_Qrqd___Sbyqd___qd__tctSQRd__lF")
  public func encore_sceneOnChange<V: Equatable>(of value: V, initial: Bool, _ action: @escaping (V, V) -> Void) -> some Scene {
    EncoreSceneChange(content: self, value: value, initial: initial, action: action)
  }

  @_silgen_name("$s7SwiftUI5ScenePAAE8onChange2of7initial_Qrqd___SbyyctSQRd__lF")
  public func encore_sceneOnChangeZero<V: Equatable>(of value: V, initial: Bool, _ action: @escaping () -> Void) -> some Scene {
    EncoreSceneChange(content: self, value: value, initial: initial, action: { _, _ in action() })
  }
}

private struct EncoreSceneChange<Content: Scene, Value: Equatable>: Scene {
  private struct Delivery: Equatable {
    let value: Value
    let action: (Value, Value) -> Void
    static func == (lhs: Self, rhs: Self) -> Bool { lhs.value == rhs.value }
  }

  private final class History {
    var last: Value
    var started = false
    init(_ value: Value) { last = value }

    func start(_ delivery: Delivery, initial: Bool) {
      guard !started else { return }
      started = true
      last = delivery.value
      // A Scene has no onAppear. Defer the initial callback until after
      // scene evaluation and discard it if this scene has gone away.
      if initial {
        DispatchQueue.main.async { [weak self] in
          guard self != nil else { return }
          delivery.action(delivery.value, delivery.value)
        }
      }
    }
  }

  let content: Content
  let value: Value
  let initial: Bool
  let action: (Value, Value) -> Void
  private var history: SwiftUI.State<History>

  init(content: Content, value: Value, initial: Bool, action: @escaping (Value, Value) -> Void) {
    self.content = content
    self.value = value
    self.initial = initial
    self.action = action
    history = SwiftUI.State(initialValue: History(value))
  }

  var body: some Scene {
    let delivery = Delivery(value: value, action: action)
    let record = history.wrappedValue
    record.start(delivery, initial: initial)
    return content.onChange(of: delivery, perform: { next in
      let old = record.last
      record.last = next.value
      if old != next.value { next.action(old, next.value) }
    })
  }
}

// Keep each observation model local to its SwiftUI subtree. Object keys
// carry identity through the generic type, without global model storage.
private struct ModelKey<Model: AnyObject>: EnvironmentKey, Hashable {
    static var defaultValue: Model? { nil }
}

private extension EnvironmentValues {
    subscript<Model: AnyObject>(encore type: ModelKey<Model>) -> Model? {
        get { self[ModelKey<Model>.self] }
        set { self[ModelKey<Model>.self] = newValue }
    }

    subscript<Model: AnyObject>(required type: ModelKey<Model>) -> Model {
        guard let model = self[ModelKey<Model>.self] else {
            preconditionFailure("No observable model in environment for \(Model.self)")
        }
        return model
    }
}

@available(iOS 17.0, *)
extension Environment {
    @_silgen_name("$s7SwiftUI11EnvironmentVyACyqd__SgGqd__mcADRszRld__C11Observation10ObservableRd__lufC")
    public init<Model: AnyObject & Observable>(encore type: Model.Type) where Value == Model? {
        self.init(\EnvironmentValues.[encore: ModelKey<Model>()])
    }
}

@available(iOS 17.0, *)
extension Environment where Value: AnyObject & Observable {
    @_silgen_name("$s7SwiftUI11EnvironmentVyACyxGxmcRlzC11Observation10ObservableRzlufC")
    public init(encoreRequired type: Value.Type) {
        self.init(\EnvironmentValues.[required: ModelKey<Value>()])
    }
}

private struct EncoreChange<Value: Equatable>: ViewModifier {
  // iOS 16 may run the callback captured by the previous render. The iOS
  // 17 overloads run the new render's action, including its fresh captures.
  // Pass it along with the value without making closure identity a change.
  private struct Delivery: Equatable {
    let value: Value
    let action: (Value, Value) -> Void
    static func == (lhs: Self, rhs: Self) -> Bool { lhs.value == rhs.value }
  }

  // Remember the last delivered value for this modifier's lifetime. Updating
  // the bookkeeping must not invalidate the view that produced the value.
  private final class History {
    var value: Value
    init(_ value: Value) { self.value = value }
  }

  let value: Value
  let initial: Bool
  let action: (Value, Value) -> Void
  private var history: SwiftUI.State<History>

  init(value: Value, initial: Bool, action: @escaping (Value, Value) -> Void) {
    self.value = value
    self.initial = initial
    self.action = action
    history = SwiftUI.State(initialValue: History(value))
  }

  func body(content: Content) -> some View {
    let changed = content.onAppear {
      history.wrappedValue.value = value
      if initial { action(value, value) }
    }.onChange(of: Delivery(value: value, action: action)) { change in
      let oldValue = history.wrappedValue.value
      history.wrappedValue.value = change.value
      if oldValue != change.value { change.action(oldValue, change.value) }
    }
    #if ENCORE_MOBILE
    changed
    #else
    if String(describing: Value.self) == "ConversationFollowupShelfHostSyncState" {
        changed.modifier(ComposerPlacement())
    } else {
        changed
    }
    #endif
  }
}

#if !ENCORE_MOBILE
private let quoteChanged = Notification.Name("EncoreComposerQuoteChanged")
@_cdecl("encore_quote_changed")
public func encoreQuoteChanged() {
    DispatchQueue.main.async {
        NotificationCenter.default.post(name: quoteChanged, object: nil)
    }
}

// The newer live inset overlay can be positioned above the navigation bar
// on iOS 16. Correct only a detached composer, retaining the existing field,
// buttons and their native gestures.
// The placeholder is a separately drawn SwiftUI text layer on iOS 16. Its
// opacity no longer follows Observation when the underlying UITextView edits.
// Only adjust the single-line drawing immediately over the field's text inset.
@MainActor
private final class ComposerFieldMonitor: ObservableObject {
    private weak var placeholder: UIView?
    private weak var current: UITextView?

    @Published var revision = 0
    private var pending: DispatchWorkItem?
    private var sawDraft = false
    private var checkedRestoredFooter = false
    private var wrapping: NSKeyValueObservation?

    // SwiftUI 16 does not observe the optional accessory or rebuild a
    // placeholder omitted during draft restoration. Recreate this subtree
    // only when one of these elements needs to change.
    func invalidate(ifEmpty: Bool = false) {
        pending?.cancel()
        let work = DispatchWorkItem { @MainActor [weak self] in
            guard let self else { return }
            self.pending = nil
            if ifEmpty && (self.current?.hasText != false || self.placeholder?.window != nil) { return }
            self.revision &+= 1
        }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(160), execute: work)
    }

    func update(_ note: Notification) {
        guard let field = note.object as? UITextView, field.window != nil,
              String(describing: type(of: field)) == "MessageInputUITextView" else { return }
        // The initial editor can appear before the restored replies.
        // Check the last row once after conversation restoration settles.
        if !checkedRestoredFooter, let window = field.window {
            checkedRestoredFooter = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak window] in
                if let window { updateReplyFooter(in: window, newlyOpened: true) }
            }
        }
        if field !== current || !field.hasText {
            wrapping = nil
            current = field
        }
        // A compact remeasurement on iOS 16 resets the live editor to one
        // line, giving the caret an infinite Y position after the first wrap.
        // Keep this field multiline only while it contains a draft.
        if field.hasText && wrapping == nil {
            let box = field.textContainer
            wrapping = box.observe(\.maximumNumberOfLines, options: [.new]) { box, change in
                if change.newValue == 1 { box.maximumNumberOfLines = 0 }
            }
            if box.maximumNumberOfLines == 1 { box.maximumNumberOfLines = 0 }
        }
        sync()
        DispatchQueue.main.async { [weak self] in self?.sync() }
    }
    func sync() {
        if let field = current, field.window != nil {
            if !field.hasText && sawDraft && placeholder?.window == nil && pending == nil {
                invalidate(ifEmpty: true)
            }
            sawDraft = field.hasText
        }
        guard let field = current, field.window != nil, field.hasText else {
            placeholder?.isHidden = false
            placeholder = nil
            return
        }
        var parent = field.superview
        while let host = parent {
            if String(describing: type(of: host)).hasPrefix("_UIHostingView") {
                let textFrame = field.convert(field.bounds, to: host)
                for label in host.subviews where String(describing: type(of: label)) == "CGDrawingView" {
                    let area = label.convert(label.bounds, to: host)
                    guard textFrame.contains(CGPoint(x: area.midX, y: area.midY)),
                          abs(area.minX - textFrame.minX - 16) < 4, area.height < 40 else { continue }
                    placeholder = label
                    label.isHidden = true
                    return
                }
                return
            }
            parent = host.superview
        }
    }
}

// An empty conversation initially measures the menu against both the
// keyboard inset and the displaced composer. Fit the hosted scroll content
// into the usable rectangle, preserving the native scroll view and buttons.
@MainActor private func fitElevatedMenu(_ panel: UIView, in menu: UIWindow, above top: CGFloat) {
    func scrollContent(_ view: UIView) -> UIScrollView? {
        if let scroll = view as? UIScrollView { return scroll }
        for child in view.subviews where !child.isHidden {
            if let result = scrollContent(child) { return result }
        }
        return nil
    }
    guard panel.transform.isIdentity, let parent = panel.superview,
          let scroll = scrollContent(panel), scroll.contentSize.height > 0 else { return }
    let visible = panel.convert(panel.bounds, to: menu)
    let inset = max(menu.safeAreaInsets.top, 8)
    let bottom = top - 8
    guard bottom - inset >= 120 else { return }
    let height = min(max(visible.height, scroll.contentSize.height), bottom - inset)
    let y = max(inset, min(visible.maxY, bottom) - height)
    guard abs(visible.minY - y) > 0.5 || abs(height - visible.height) > 0.5 else { return }
    let target = CGRect(x: visible.minX, y: y, width: visible.width, height: height)
    UIView.performWithoutAnimation {
        panel.frame = menu.convert(target, to: parent)
        panel.setNeedsLayout()
        panel.layoutIfNeeded()
    }
}

private struct ComposerPlacement: ViewModifier {
    @StateObject private var field = ComposerFieldMonitor()
    private var frame = SwiftUI.State(initialValue: CGRect.zero)
    private var keyboardTop = SwiftUI.State<CGFloat?>(initialValue: nil)
    private var window: UIWindow? {
        UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first
    }
    private var adjustment: CGFloat {
        let rect = frame.wrappedValue
        guard let window, rect.width > 0.7 * window.bounds.width,
              rect.height > 0, rect.minY < window.safeAreaInsets.top + 44 else { return 0 }
        let safe = window.safeAreaLayoutGuide.layoutFrame.maxY
        let top = keyboardTop.wrappedValue ?? window.keyboardLayoutGuide.layoutFrame.minY
        let bottom = top > 0 ? min(safe, top) : safe
        return max(0, bottom - rect.maxY - 10)
    }

    func body(content: Content) -> some View {
        content.id(field.revision).offset(y: adjustment)
            .onReceive(NotificationCenter.default.publisher(for: quoteChanged)) { _ in field.invalidate() }
            .background(GeometryReader { geo in
                let rect = geo.frame(in: .global)
                Color.clear.onAppear { frame.wrappedValue = rect }
                    .onChange(of: rect) { frame.wrappedValue = $0 }
            })
            // Keep the existing keyboard and the app's menu interactive.
            // UIKit 16 does not account for the keyboard in the elevated window.
            .onReceive(NotificationCenter.default.publisher(for: UIWindow.didBecomeVisibleNotification)) { note in
                guard let menu = note.object as? UIWindow,
                      String(describing: type(of: menu)) == "ElevatedPresentationWindow",
                      let owner = menu.windowScene?.windows.first(where: { $0.windowLevel == .normal && !$0.isHidden }) else { return }
                let screenTop = keyboardTop.wrappedValue ?? owner.keyboardLayoutGuide.layoutFrame.minY
                guard screenTop > 0, screenTop < menu.bounds.maxY - menu.safeAreaInsets.bottom else { return }
                for delay in [0.0, 0.12, 0.35, 0.7, 1.05] {
                    DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak menu] in
                        guard let menu, !menu.isHidden else { return }
                        let top = menu.convert(CGPoint(x: 0, y: screenTop), from: nil).y
                        for container in menu.subviews {
                            for panel in container.subviews where String(describing: type(of: panel)) == "AnchoredZoomPresentationChromeView" {
                                fitElevatedMenu(panel, in: menu, above: top)
                            }
                        }
                    }
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: UITextView.textDidBeginEditingNotification)) { field.update($0) }
            .onReceive(NotificationCenter.default.publisher(for: UITextView.textDidChangeNotification)) { field.update($0) }
            .onReceive(NotificationCenter.default.publisher(for: UITextView.textDidEndEditingNotification)) { field.update($0) }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)) { note in
                guard let end = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else { return }
                let duration = note.userInfo?[UIResponder.keyboardAnimationDurationUserInfoKey] as? Double ?? 0.25
                withAnimation(.easeOut(duration: duration)) { keyboardTop.wrappedValue = end.minY }
                DispatchQueue.main.asyncAfter(deadline: .now() + duration) { field.sync() }
            }
    }
}

// Message rows live in independent SwiftUI hosting trees. Coalesce changes
// while the reply is streaming and refresh only a stale, completed row.
private var pendingActions: DispatchWorkItem?
@_cdecl("encore_row_actions_changed")
public func encoreRowActionsChanged(_ show: Bool) {
    DispatchQueue.main.async {
        pendingActions?.cancel()
        pendingActions = nil
        guard show else { return }
        let item = DispatchWorkItem { @MainActor in
            pendingActions = nil
            for scene in UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }) {
                if let window = scene.windows.first(where: { $0.windowLevel == .normal && !$0.isHidden }) {
                    updateReplyFooter(in: window)
                }
            }
        }
        pendingActions = item
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(350), execute: item)
    }
}

@MainActor private func updateReplyFooter(in host: UIView, newlyOpened: Bool = false) {
    if let list = host as? UICollectionView {
        guard let cell = list.visibleCells.max(by: { $0.frame.maxY < $1.frame.maxY }),
              String(describing: type(of: cell)) == "ChatCollectionViewCell",
              let path = list.indexPath(for: cell),
              path.section == list.numberOfSections - 1,
              path.item == list.numberOfItems(inSection: path.section) - 1,
              !cell.isHidden, let content = cell.contentView.subviews.first,
              String(describing: type(of: content)).hasPrefix("UIHostingContentView") else { return }
        let strip = content.subviews.filter { item in
            guard !item.isHidden, item.alpha == 0, item.bounds.width < 48,
                  item.bounds.height <= 40, item.frame.minY >= content.bounds.height - 40 else { return false }
            let kind = String(describing: type(of: item))
            return kind == "_UIInheritedView" || kind == "_UIGraphicsView"
        }
        // Some restored rows reserve an entire extra section below the
        // action buttons but leave the app's guest model notice undrawn.
        // Never rebuild an actively selected or scrolling message.
        func hasResponder(_ view: UIView) -> Bool {
            view.isFirstResponder || view.subviews.contains(where: hasResponder)
        }
        let restoredReply = newlyOpened && !list.isDragging && !list.isDecelerating && !list.isTracking &&
            content.subviews.contains { $0.subviews.first is UIButton } &&
            content.subviews.filter { !$0.isHidden && $0.alpha > 0 }.allSatisfy {
                $0.frame.maxY < content.bounds.height - 64
            } && !hasResponder(content)
        guard restoredReply || (strip.count >= 2 && strip.contains(where: {
            $0.subviews.first?.subviews.first is UIButton
        })) else { return }
        guard let host = content as? UIView & UIContentView else { return }
        let config = host.configuration
        guard let inactive = (config as? ReplyContent)?.emptyRow() else { return }
        UIView.performWithoutAnimation {
            host.configuration = inactive
            host.setNeedsLayout()
            host.layoutIfNeeded()
            host.configuration = config
            host.setNeedsLayout()
            host.layoutIfNeeded()
        }
        return
    }
    for child in host.subviews where !child.isHidden { updateReplyFooter(in: child, newlyOpened: newlyOpened) }
}

// An iOS 16 UIHostingConfiguration doesn't track Observable reads from its
// view body. Re-evaluate the same hosted optional row with the same modifiers
// and its original configuration, without changing the collection's snapshot.
private protocol OptionalRowContent {
    func cleared() -> Self
}
extension Optional: OptionalRowContent {
    fileprivate func cleared() -> Self { nil }
}
extension ModifiedContent: OptionalRowContent where Content: OptionalRowContent {
    fileprivate func cleared() -> Self {
        ModifiedContent(content: content.cleared(), modifier: modifier)
    }
}
private protocol ReplyContent {
    @MainActor func emptyRow() -> UIContentConfiguration?
}
extension UIHostingConfiguration: ReplyContent where Content: OptionalRowContent, Background == EmptyView {
    @MainActor fileprivate func emptyRow() -> UIContentConfiguration? {
        for element in Mirror(reflecting: self).children {
            if let row = element.value as? Content {
                return UIHostingConfiguration { row.cleared() }.margins(.all, 0)
            }
        }
        return nil
    }
}
#endif
