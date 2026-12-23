import Foundation
import CoreGraphics

// iOS 27 UIKitCore's UITextInputLayoutControllerBridge: an NSObject that owns an
// NSTextLayoutManager, a UITextInputController and a _UITextLayoutController, and forwards the
// UITextInput position/range/selection/marked-text API to them (SwiftUI's TextInputBaseView
// and TextSelectionInteractionView sit on top of it).
//
// iOS 16 has the same UITextInputController and a TextKit 2 layout controller, so the
// methods forward to those (via the C helpers in Text_Bridge.m, because the Swift module
// cannot name the private classes). `textOrigin` is not supported by iOS 16, so it is applied
// here: points are moved into text container space, rects back into the owner's space.
// Declaration order follows UIKitCore 27 (it fixes the vtable layout).
open class UITextInputLayoutControllerBridge: NSObject {
    let textLayoutManager: NSTextLayoutManager
    private let encoreInputController: NSObject?
    private let encoreLayoutController: NSObject?
    private weak var encoreView: (UIView & UITextInput)?
    private var encoreTextOrigin: CGPoint?

    open var textOrigin: CGPoint? {
        get { encoreTextOrigin }
        set { encoreTextOrigin = newValue }
    }

    public init(textLayoutManager: NSTextLayoutManager, view: UIView & UITextInput) {
        self.textLayoutManager = textLayoutManager
        self.encoreView = view
        let controllers = EncoreTextCreateControllers(textLayoutManager, view)
        self.encoreLayoutController = controllers?.first
        self.encoreInputController = controllers?.last
        super.init()
    }

    private var encoreOrigin: CGPoint { encoreTextOrigin ?? .zero }

    private func encoreToContainer(_ point: CGPoint) -> CGPoint {
        let o = encoreOrigin
        return CGPoint(x: point.x - o.x, y: point.y - o.y)
    }

    private func encoreToOwner(_ rect: CGRect) -> CGRect {
        let o = encoreOrigin
        return rect.offsetBy(dx: o.x, dy: o.y)
    }

    open func invalidateLayout() {
        EncoreTextInvalidateLayout(textLayoutManager, encoreInputController)
    }

    open func characterRange(for range: UITextRange) -> NSRange {
        EncoreTextCharacterRangeForTextRange(encoreLayoutController, range)
    }

    open func textRange(for range: NSRange) -> UITextRange? {
        EncoreTextTextRangeForCharacterRange(encoreLayoutController, range)
    }

    open func text(in range: UITextRange) -> String? {
        EncoreTextInRange(encoreInputController, range)
    }

    open func replace(_ range: UITextRange, withText text: String) {
        EncoreTextReplaceRange(encoreInputController, range, text)
    }

    open var selectedTextRange: UITextRange? {
        get { EncoreTextSelectedTextRange(encoreInputController) }
        set { EncoreTextSetSelectedTextRange(encoreInputController, newValue) }
    }

    open func setMarkedText(_ markedText: String?, selectedRange: NSRange) {
        EncoreTextSetMarkedText(encoreInputController, markedText, selectedRange)
    }

    open func unmarkText() {
        EncoreTextUnmarkText(encoreInputController)
    }

    open var beginningOfDocument: UITextPosition {
        EncoreTextBeginningOfDocument(encoreInputController) ?? UITextPosition()
    }

    open var endOfDocument: UITextPosition {
        EncoreTextEndOfDocument(encoreInputController) ?? UITextPosition()
    }

    open func textRange(from fromPosition: UITextPosition, to toPosition: UITextPosition) -> UITextRange? {
        EncoreTextRangeFromTo(encoreInputController, fromPosition, toPosition)
    }

    open func position(from position: UITextPosition, offset: Int) -> UITextPosition? {
        EncoreTextPositionFromOffset(encoreInputController, position, offset)
    }

    open func position(from position: UITextPosition, in direction: UITextLayoutDirection, offset: Int) -> UITextPosition? {
        EncoreTextPositionFromInDirectionOffset(encoreInputController, position, direction.rawValue, offset)
    }

    open func offset(from fromPosition: UITextPosition, to toPosition: UITextPosition) -> Int {
        EncoreTextOffsetFromTo(encoreInputController, fromPosition, toPosition)
    }

    open func compare(_ position: UITextPosition, to other: UITextPosition) -> ComparisonResult {
        ComparisonResult(rawValue: EncoreTextComparePositionTo(encoreInputController, position, other)) ?? .orderedSame
    }

    open func position(within range: UITextRange, farthestIn direction: UITextLayoutDirection) -> UITextPosition? {
        EncoreTextPositionWithinFarthest(encoreInputController, range, direction.rawValue)
    }

    open func characterRange(byExtending position: UITextPosition, in direction: UITextLayoutDirection) -> UITextRange? {
        EncoreTextCharacterRangeByExtending(encoreInputController, position, direction.rawValue)
    }

    open func baseWritingDirection(for position: UITextPosition, in direction: UITextStorageDirection) -> NSWritingDirection {
        NSWritingDirection(rawValue: EncoreTextBaseWritingDirection(encoreInputController, position, direction.rawValue))
            ?? .natural
    }

    open func setBaseWritingDirection(_ writingDirection: NSWritingDirection, for range: UITextRange) {
        EncoreTextSetBaseWritingDirection(encoreInputController, writingDirection.rawValue, range)
    }

    open func firstRect(for range: UITextRange) -> CGRect {
        encoreToOwner(EncoreTextFirstRect(encoreInputController, range))
    }

    open func caretRect(for position: UITextPosition) -> CGRect {
        encoreToOwner(EncoreTextCaretRect(encoreInputController, position))
    }

    open func selectionRects(for range: UITextRange) -> [UITextSelectionRect] {
        EncoreTextSelectionRects(encoreInputController, range, encoreOrigin)
    }

    open func closestPosition(to point: CGPoint) -> UITextPosition? {
        EncoreTextClosestPosition(encoreInputController, encoreToContainer(point))
    }

    open func closestPosition(to point: CGPoint, within range: UITextRange) -> UITextPosition? {
        EncoreTextClosestPositionWithin(encoreInputController, encoreToContainer(point), range)
    }

    open func characterRange(at point: CGPoint) -> UITextRange? {
        EncoreTextCharacterRangeAtPoint(encoreInputController, encoreToContainer(point))
    }

    open var tokenizer: UITextInputTokenizer {
        if let t = EncoreTextTokenizer(encoreInputController) { return t }
        if let view = encoreView { return UITextInputStringTokenizer(textInput: view) }
        return UITextInputStringTokenizer(textInput: UITextView())
    }

    open var inputDelegate: UITextInputDelegate? {
        get { EncoreTextInputDelegate(encoreInputController) }
        set { EncoreTextSetInputDelegate(encoreInputController, newValue) }
    }

    open func insertText(_ text: String) {
        EncoreTextInsertText(encoreInputController, text)
    }

    open func deleteBackward() {
        EncoreTextDeleteBackward(encoreInputController)
    }
}
