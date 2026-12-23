// Backing functions for UITextInputLayoutControllerBridge (Text_Bridge.swift).
//
// iOS 27 UIKitCore builds `_UITextLayoutControllerBase.layoutControllerWithTextView:textContainer:`
// plus `UITextInputController initWithTextLayoutController:` and forwards the UITextInput API
// to the latter. iOS 16 has the same two classes, but spells the layout controller
// `_UITextKit2LayoutController initWithTextView:textContainer:` (the text view is weak and may
// be nil). Everything here is guarded: a missing class or selector gives nil / zero.
#import "Text.h"
#import <objc/message.h>
#import <objc/runtime.h>

@protocol EncoreTextLayoutControllerRanges <NSObject>
- (NSRange)characterRangeForTextRange:(UITextRange *)range;
- (UITextRange *)textRangeForCharacterRange:(NSRange)range;
@end

// UITextSelectionRect that reports the wrapped rect translated by the text origin.
@interface EncoreTextOffsetSelectionRect : UITextSelectionRect
- (instancetype)initWithBase:(UITextSelectionRect *)base origin:(CGPoint)origin;
@end

@implementation EncoreTextOffsetSelectionRect {
    UITextSelectionRect *_base;
    CGPoint _origin;
}
- (instancetype)initWithBase:(UITextSelectionRect *)base origin:(CGPoint)origin {
    if ((self = [super init])) {
        _base = base;
        _origin = origin;
    }
    return self;
}
- (CGRect)rect { return CGRectOffset(_base.rect, _origin.x, _origin.y); }
- (NSWritingDirection)writingDirection { return _base.writingDirection; }
- (BOOL)containsStart { return _base.containsStart; }
- (BOOL)containsEnd { return _base.containsEnd; }
- (BOOL)isVertical { return _base.isVertical; }
@end

#define ENCORE_TI(ic) ((id<UITextInput>)(ic))
#define ENCORE_CAN(ic, sel) ((ic) != nil && [(ic) respondsToSelector:@selector(sel)])

NSArray<NSObject *> *EncoreTextCreateControllers(NSTextLayoutManager *tlm, UIView *view) {
    @try {
        NSTextContainer *container = tlm.textContainer;
        // The iOS 16 layout controller asserts on a manager without an NSTextContentStorage.
        if (!container || ![tlm.textContentManager isKindOfClass:[NSTextContentStorage class]]) return nil;
        Class layoutClass = NSClassFromString(@"_UITextKit2LayoutController");
        Class inputClass = NSClassFromString(@"UITextInputController");
        SEL layoutInit = NSSelectorFromString(@"initWithTextView:textContainer:");
        SEL inputInit = NSSelectorFromString(@"initWithTextLayoutController:");
        if (!layoutClass || !inputClass || ![layoutClass instancesRespondToSelector:layoutInit] ||
            ![inputClass instancesRespondToSelector:inputInit])
            return nil;

        id layout = ((id(*)(id, SEL, id, id))objc_msgSend)([layoutClass alloc], layoutInit, nil, container);
        if (!layout) return nil;
        id input = ((id(*)(id, SEL, id))objc_msgSend)([inputClass alloc], inputInit, layout);
        if (!input) return nil;

        SEL overrideView = NSSelectorFromString(@"setOverrideTextInputView:");
        if ([input respondsToSelector:overrideView])
            ((void (*)(id, SEL, id))objc_msgSend)(input, overrideView, view);
        if ([view conformsToProtocol:@protocol(NSTextViewportLayoutControllerDelegate)])
            tlm.textViewportLayoutController.delegate = (id<NSTextViewportLayoutControllerDelegate>)view;
        return @[ layout, input ];
    } @catch (NSException *exception) {
        return nil;
    }
}

void EncoreTextInvalidateLayout(NSTextLayoutManager *tlm, NSObject *ic) {
    NSTextContainer *container = tlm.textContainer;
    SEL changed = NSSelectorFromString(@"textContainerChangedGeometry:");
    if (container && [tlm respondsToSelector:changed])
        ((void (*)(id, SEL, id))objc_msgSend)(tlm, changed, container);
    SEL geometry = NSSelectorFromString(@"_selectionGeometryChanged");
    if (ic && [ic respondsToSelector:geometry]) ((void (*)(id, SEL))objc_msgSend)(ic, geometry);
    [tlm.textViewportLayoutController layoutViewport];
}

UITextPosition *EncoreTextBeginningOfDocument(NSObject *ic) {
    return ENCORE_CAN(ic, beginningOfDocument) ? ENCORE_TI(ic).beginningOfDocument : nil;
}

UITextPosition *EncoreTextEndOfDocument(NSObject *ic) {
    return ENCORE_CAN(ic, endOfDocument) ? ENCORE_TI(ic).endOfDocument : nil;
}

UITextRange *EncoreTextSelectedTextRange(NSObject *ic) {
    return ENCORE_CAN(ic, selectedTextRange) ? ENCORE_TI(ic).selectedTextRange : nil;
}

void EncoreTextSetSelectedTextRange(NSObject *ic, UITextRange *range) {
    if (ENCORE_CAN(ic, setSelectedTextRange:)) ENCORE_TI(ic).selectedTextRange = range;
}

UITextRange *EncoreTextRangeFromTo(NSObject *ic, UITextPosition *from, UITextPosition *to) {
    return ENCORE_CAN(ic, textRangeFromPosition:toPosition:) ? [ENCORE_TI(ic) textRangeFromPosition:from toPosition:to] : nil;
}

UITextPosition *EncoreTextPositionFromOffset(NSObject *ic, UITextPosition *from, NSInteger offset) {
    return ENCORE_CAN(ic, positionFromPosition:offset:) ? [ENCORE_TI(ic) positionFromPosition:from offset:offset] : nil;
}

UITextPosition *EncoreTextPositionFromInDirectionOffset(NSObject *ic, UITextPosition *from, NSInteger direction,
                                                        NSInteger offset) {
    return ENCORE_CAN(ic, positionFromPosition:inDirection:offset:)
        ? [ENCORE_TI(ic) positionFromPosition:from inDirection:(UITextLayoutDirection)direction offset:offset]
        : nil;
}

UITextPosition *EncoreTextPositionWithinFarthest(NSObject *ic, UITextRange *range, NSInteger direction) {
    return ENCORE_CAN(ic, positionWithinRange:farthestInDirection:)
        ? [ENCORE_TI(ic) positionWithinRange:range farthestInDirection:(UITextLayoutDirection)direction]
        : nil;
}

UITextRange *EncoreTextCharacterRangeByExtending(NSObject *ic, UITextPosition *position, NSInteger direction) {
    return ENCORE_CAN(ic, characterRangeByExtendingPosition:inDirection:)
        ? [ENCORE_TI(ic) characterRangeByExtendingPosition:position inDirection:(UITextLayoutDirection)direction]
        : nil;
}

NSInteger EncoreTextOffsetFromTo(NSObject *ic, UITextPosition *from, UITextPosition *to) {
    return ENCORE_CAN(ic, offsetFromPosition:toPosition:) ? [ENCORE_TI(ic) offsetFromPosition:from toPosition:to] : 0;
}

NSInteger EncoreTextComparePositionTo(NSObject *ic, UITextPosition *a, UITextPosition *b) {
    return ENCORE_CAN(ic, comparePosition:toPosition:) ? (NSInteger)[ENCORE_TI(ic) comparePosition:a toPosition:b]
                                                      : (NSInteger)NSOrderedSame;
}

UITextPosition *EncoreTextClosestPosition(NSObject *ic, CGPoint point) {
    return ENCORE_CAN(ic, closestPositionToPoint:) ? [ENCORE_TI(ic) closestPositionToPoint:point] : nil;
}

UITextPosition *EncoreTextClosestPositionWithin(NSObject *ic, CGPoint point, UITextRange *range) {
    return ENCORE_CAN(ic, closestPositionToPoint:withinRange:) ? [ENCORE_TI(ic) closestPositionToPoint:point withinRange:range] : nil;
}

UITextRange *EncoreTextCharacterRangeAtPoint(NSObject *ic, CGPoint point) {
    return ENCORE_CAN(ic, characterRangeAtPoint:) ? [ENCORE_TI(ic) characterRangeAtPoint:point] : nil;
}

CGRect EncoreTextCaretRect(NSObject *ic, UITextPosition *position) {
    return ENCORE_CAN(ic, caretRectForPosition:) ? [ENCORE_TI(ic) caretRectForPosition:position] : CGRectZero;
}

CGRect EncoreTextFirstRect(NSObject *ic, UITextRange *range) {
    return ENCORE_CAN(ic, firstRectForRange:) ? [ENCORE_TI(ic) firstRectForRange:range] : CGRectZero;
}

NSArray<UITextSelectionRect *> *EncoreTextSelectionRects(NSObject *ic, UITextRange *range, CGPoint origin) {
    if (!ENCORE_CAN(ic, selectionRectsForRange:)) return @[];
    NSArray<UITextSelectionRect *> *rects = [ENCORE_TI(ic) selectionRectsForRange:range];
    if (!rects) return @[];
    if (origin.x == 0 && origin.y == 0) return rects;
    NSMutableArray<UITextSelectionRect *> *moved = [NSMutableArray arrayWithCapacity:rects.count];
    for (UITextSelectionRect *rect in rects)
        [moved addObject:[[EncoreTextOffsetSelectionRect alloc] initWithBase:rect origin:origin]];
    return moved;
}

NSString *EncoreTextInRange(NSObject *ic, UITextRange *range) {
    return ENCORE_CAN(ic, textInRange:) ? [ENCORE_TI(ic) textInRange:range] : nil;
}

void EncoreTextReplaceRange(NSObject *ic, UITextRange *range, NSString *text) {
    if (ENCORE_CAN(ic, replaceRange:withText:)) [ENCORE_TI(ic) replaceRange:range withText:text];
}

void EncoreTextInsertText(NSObject *ic, NSString *text) {
    if (ENCORE_CAN(ic, insertText:)) [(id<UIKeyInput>)ic insertText:text];
}

void EncoreTextDeleteBackward(NSObject *ic) {
    if (ENCORE_CAN(ic, deleteBackward)) [(id<UIKeyInput>)ic deleteBackward];
}

void EncoreTextSetMarkedText(NSObject *ic, NSString *text, NSRange selectedRange) {
    if (ENCORE_CAN(ic, setMarkedText:selectedRange:)) [ENCORE_TI(ic) setMarkedText:text selectedRange:selectedRange];
}

void EncoreTextUnmarkText(NSObject *ic) {
    if (ENCORE_CAN(ic, unmarkText)) [ENCORE_TI(ic) unmarkText];
}

NSInteger EncoreTextBaseWritingDirection(NSObject *ic, UITextPosition *position, NSInteger storageDirection) {
    return ENCORE_CAN(ic, baseWritingDirectionForPosition:inDirection:)
        ? (NSInteger)[ENCORE_TI(ic) baseWritingDirectionForPosition:position
                                                        inDirection:(UITextStorageDirection)storageDirection]
        : (NSInteger)NSWritingDirectionNatural;
}

void EncoreTextSetBaseWritingDirection(NSObject *ic, NSInteger direction, UITextRange *range) {
    if (ENCORE_CAN(ic, setBaseWritingDirection:forRange:))
        [ENCORE_TI(ic) setBaseWritingDirection:(NSWritingDirection)direction forRange:range];
}

id<UITextInputDelegate> EncoreTextInputDelegate(NSObject *ic) {
    return ENCORE_CAN(ic, inputDelegate) ? ENCORE_TI(ic).inputDelegate : nil;
}

void EncoreTextSetInputDelegate(NSObject *ic, id<UITextInputDelegate> delegate) {
    if (ENCORE_CAN(ic, setInputDelegate:)) ENCORE_TI(ic).inputDelegate = delegate;
}

id<UITextInputTokenizer> EncoreTextTokenizer(NSObject *ic) {
    return ENCORE_CAN(ic, tokenizer) ? ENCORE_TI(ic).tokenizer : nil;
}

NSRange EncoreTextCharacterRangeForTextRange(NSObject *lc, UITextRange *range) {
    if (lc && [lc respondsToSelector:@selector(characterRangeForTextRange:)])
        return [(id<EncoreTextLayoutControllerRanges>)lc characterRangeForTextRange:range];
    return NSMakeRange(NSNotFound, 0);
}

UITextRange *EncoreTextTextRangeForCharacterRange(NSObject *lc, NSRange range) {
    if (lc && [lc respondsToSelector:@selector(textRangeForCharacterRange:)])
        return [(id<EncoreTextLayoutControllerRanges>)lc textRangeForCharacterRange:range];
    return nil;
}
