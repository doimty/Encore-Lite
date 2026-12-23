// Text cluster helper declarations (see UIKitSeam.h)
//
// C entry points implemented in Text_Bridge.m. They back the Swift class
// UITextInputLayoutControllerBridge (Text_Bridge.swift) by forwarding to the iOS 16
// UITextInputController / _UITextKit2LayoutController, which Swift cannot name.
// Every function tolerates a nil controller and a controller that lacks the selector:
// it then returns nil / zero / NO.
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

// Builds [layoutController, inputController] for an NSTextLayoutManager, or nil when the
// iOS 16 classes are unavailable or the manager has no NSTextContentStorage / container.
NSArray<NSObject *> *_Nullable EncoreTextCreateControllers(NSTextLayoutManager *tlm, UIView *view);

// Layout.
void EncoreTextInvalidateLayout(NSTextLayoutManager *tlm, NSObject *_Nullable ic);

// Positions and ranges.
UITextPosition *_Nullable EncoreTextBeginningOfDocument(NSObject *_Nullable ic);
UITextPosition *_Nullable EncoreTextEndOfDocument(NSObject *_Nullable ic);
UITextRange *_Nullable EncoreTextSelectedTextRange(NSObject *_Nullable ic);
void EncoreTextSetSelectedTextRange(NSObject *_Nullable ic, UITextRange *_Nullable range);
UITextRange *_Nullable EncoreTextRangeFromTo(NSObject *_Nullable ic, UITextPosition *from, UITextPosition *to);
UITextPosition *_Nullable EncoreTextPositionFromOffset(NSObject *_Nullable ic, UITextPosition *from, NSInteger offset);
UITextPosition *_Nullable EncoreTextPositionFromInDirectionOffset(NSObject *_Nullable ic, UITextPosition *from,
                                                                  NSInteger direction, NSInteger offset);
UITextPosition *_Nullable EncoreTextPositionWithinFarthest(NSObject *_Nullable ic, UITextRange *range, NSInteger direction);
UITextRange *_Nullable EncoreTextCharacterRangeByExtending(NSObject *_Nullable ic, UITextPosition *position,
                                                           NSInteger direction);
NSInteger EncoreTextOffsetFromTo(NSObject *_Nullable ic, UITextPosition *from, UITextPosition *to);
NSInteger EncoreTextComparePositionTo(NSObject *_Nullable ic, UITextPosition *a, UITextPosition *b);
UITextPosition *_Nullable EncoreTextClosestPosition(NSObject *_Nullable ic, CGPoint point);
UITextPosition *_Nullable EncoreTextClosestPositionWithin(NSObject *_Nullable ic, CGPoint point, UITextRange *range);
UITextRange *_Nullable EncoreTextCharacterRangeAtPoint(NSObject *_Nullable ic, CGPoint point);

// Geometry (in text container coordinates; the Swift side applies the text origin).
CGRect EncoreTextCaretRect(NSObject *_Nullable ic, UITextPosition *position);
CGRect EncoreTextFirstRect(NSObject *_Nullable ic, UITextRange *range);
NSArray<UITextSelectionRect *> *EncoreTextSelectionRects(NSObject *_Nullable ic, UITextRange *range, CGPoint origin);

// Text editing.
NSString *_Nullable EncoreTextInRange(NSObject *_Nullable ic, UITextRange *range);
void EncoreTextReplaceRange(NSObject *_Nullable ic, UITextRange *range, NSString *text);
void EncoreTextInsertText(NSObject *_Nullable ic, NSString *text);
void EncoreTextDeleteBackward(NSObject *_Nullable ic);
void EncoreTextSetMarkedText(NSObject *_Nullable ic, NSString *_Nullable text, NSRange selectedRange);
void EncoreTextUnmarkText(NSObject *_Nullable ic);

// Writing direction.
NSInteger EncoreTextBaseWritingDirection(NSObject *_Nullable ic, UITextPosition *position, NSInteger storageDirection);
void EncoreTextSetBaseWritingDirection(NSObject *_Nullable ic, NSInteger direction, UITextRange *range);

// Delegate, tokenizer.
id<UITextInputDelegate> _Nullable EncoreTextInputDelegate(NSObject *_Nullable ic);
void EncoreTextSetInputDelegate(NSObject *_Nullable ic, id<UITextInputDelegate> _Nullable delegate);
id<UITextInputTokenizer> _Nullable EncoreTextTokenizer(NSObject *_Nullable ic);

// NSRange <-> UITextRange via the layout controller.
NSRange EncoreTextCharacterRangeForTextRange(NSObject *_Nullable lc, UITextRange *range);
UITextRange *_Nullable EncoreTextTextRangeForCharacterRange(NSObject *_Nullable lc, NSRange range);

NS_ASSUME_NONNULL_END
