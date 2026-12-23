// SwiftUI 27 draws a TextKit 2 layout fragment at a point that expects its lines' positions relative to the
// fragment. iOS 16 reports a line's x relative to the text container (it includes the alignment offset, and the
// fragment's own x is the smallest of them), so centred or trailing text was offset twice and clipped. Take the
// fragment's x back out of the draw point, only when the ported SwiftUI is drawing: UIKit's own text views expect
// iOS 16's behaviour.
#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <CoreText/CoreText.h>
#import <dlfcn.h>
#import <objc/message.h>
#import <objc/runtime.h>

static void (*EncoreFragmentDraw)(id, SEL, CGPoint, CGContextRef);
static CGRect (*EncoreLineBounds)(id, SEL);

static BOOL EncoreFromSwiftUI(const void *caller) {
    Dl_info info;
    return dladdr(caller, &info) && info.dli_fname && strstr(info.dli_fname, "/encore27/SwiftUI");
}

static CGFloat EncoreFragmentX(id fragment) {
    return fragment ? ((CGRect (*)(id, SEL))objc_msgSend)(fragment, sel_registerName("layoutFragmentFrame")).origin.x : 0;
}

static void EncoreDrawFragment(id fragment, SEL selector, CGPoint point, CGContextRef context) {
    if (EncoreFromSwiftUI(__builtin_return_address(0))) point.x -= EncoreFragmentX(fragment);
    EncoreFragmentDraw(fragment, selector, point, context);
}

// In the layout a TextRenderer draws from, iOS 16 can report a line that ends in a newline wider than its text (the
// newline gets an advance) and aligns it by that width, leaving centred text off by half of it. Use Core Text's width.
static void EncoreTrimNewlineAdvance(id line, CGRect *bounds) {
    NSRange range = ((NSRange (*)(id, SEL))objc_msgSend)(line, sel_registerName("characterRange"));
    NSAttributedString *text = ((id (*)(id, SEL))objc_msgSend)(line, sel_registerName("attributedString"));
    if (!range.length || NSMaxRange(range) > text.length || [text.string characterAtIndex:NSMaxRange(range) - 1] != '\n') return;
    id style = [text attribute:@"NSParagraphStyle" atIndex:range.location effectiveRange:NULL];
    NSInteger alignment = [[style valueForKey:@"alignment"] integerValue];
    CGFloat flush = alignment == 1 ? 0.5 : alignment == 2 ? 1 : 0;   // UIKit's centre and right
    if (!flush) return;
    CTTypesetterRef typesetter = CTTypesetterCreateWithAttributedString((__bridge CFAttributedStringRef)text);
    CTLineRef measured = CTTypesetterCreateLine(typesetter, CFRangeMake(range.location, range.length));
    CGFloat width = CTLineGetTypographicBounds(measured, NULL, NULL, NULL);
    CFRelease(measured);
    CFRelease(typesetter);
    CGFloat extra = bounds->size.width - width;
    if (extra > 0.5) {
        bounds->origin.x += extra * flush;
        bounds->size.width = width;
    }
}

// Text.Layout (TextRenderer) reads each line's bounds itself and adds the fragment's origin.
static CGRect EncoreTypographicBounds(id line, SEL selector) {
    CGRect bounds = EncoreLineBounds(line, selector);
    if (EncoreFromSwiftUI(__builtin_return_address(0))) {
        EncoreTrimNewlineAdvance(line, &bounds);
        bounds.origin.x -= EncoreFragmentX(((id (*)(id, SEL))objc_msgSend)(line, sel_registerName("textLayoutFragment")));
    }
    return bounds;
}

__attribute__((constructor)) static void EncoreInstallFragmentDraw(void) {
    Class fragment = NSClassFromString(@"NSTextLayoutFragment");
    Method method = fragment ? class_getInstanceMethod(fragment, sel_registerName("drawAtPoint:inContext:")) : NULL;
    if (method) EncoreFragmentDraw = (void *)method_setImplementation(method, (IMP)EncoreDrawFragment);
    Class line = NSClassFromString(@"NSTextLineFragment");
    Method bounds = line ? class_getInstanceMethod(line, sel_registerName("typographicBounds")) : NULL;
    if (bounds) EncoreLineBounds = (void *)method_setImplementation(bounds, (IMP)EncoreTypographicBounds);
}
