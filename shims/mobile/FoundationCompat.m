// App-neutral Foundation selectors introduced after iOS 16.
// Only adds methods that are absent; existing system implementations win.
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <objc/message.h>

static id encoreURLWithString(id self, SEL _cmd, id string, BOOL encodingInvalidCharacters) {
    return ((id (*)(id, SEL, id))objc_msgSend)(self, sel_registerName("URLWithString:"), string);
}

static id encoreURLInitWithString(id self, SEL _cmd, id string, BOOL encodingInvalidCharacters) {
    return ((id (*)(id, SEL, id))objc_msgSend)(self, sel_registerName("initWithString:"), string);
}

static void encoreAddMethod(Class cls, const char *name, IMP imp, const char *types) {
    SEL selector = sel_registerName(name);
    if (cls && !class_getInstanceMethod(cls, selector)) {
        class_addMethod(cls, selector, imp, types);
    }
}

__attribute__((constructor))
static void installFoundationCompatibility(void) {
    Class url = objc_getClass("NSURL");
    if (!url) return;
    encoreAddMethod(object_getClass((id)url), "URLWithString:encodingInvalidCharacters:",
                    (IMP)encoreURLWithString, "@@:@B");
    encoreAddMethod(url, "initWithString:encodingInvalidCharacters:",
                    (IMP)encoreURLInitWithString, "@@:@B");
}
