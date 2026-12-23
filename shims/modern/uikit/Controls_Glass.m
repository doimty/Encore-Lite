// Controls slice: UIButton.Configuration.glass() / prominentGlass() / clearGlass() / prominentClearGlass().
//
// iOS 16's libswiftUIKit (re-exported by EncoreModern16) already owns the UIButton.Configuration struct: a
// single reference to an `ObjCImplWrapper<UIButtonConfiguration, _>` object, with the UIButtonConfiguration at
// offset 16. UIButton.Configuration is nested in an extension of an ObjC class, so it cannot be declared in the
// stub module (@_originallyDefinedIn is top-level only), and declaring a second copy in the seam would split the
// type's identity. These four iOS 26 factories are therefore written against the Swift calling convention
// directly: they call the overlay's own plain()/gray()/filled()/tinted() (found by symbol name) to obtain a
// genuine overlay value and then make it capsule shaped, which is what glass controls look like.
//
//   glass() -> gray()   prominentGlass() -> filled()   clearGlass() -> plain()   prominentClearGlass() -> tinted()
//
// Result convention: UIButton.Configuration is a non-frozen struct, so Swift returns it through the indirect
// result register (x8, swift_indirect_result); the static methods take no other argument (thin metatype).
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <dlfcn.h>
#import "Controls.h"

typedef void (*EncoreConfigurationFactory)(void *__attribute__((swift_indirect_result)) result) __attribute__((swiftcall));

static void encoreCapsuleConfiguration(void *result, const char *overlaySymbol) {
    EncoreConfigurationFactory factory = (EncoreConfigurationFactory)dlsym(RTLD_DEFAULT, overlaySymbol);
    if (!factory) {
        // The overlay is always present next to UIKit on iOS 16; without it there is nothing sensible to return.
        *(void **)result = NULL;
        return;
    }
    factory(result);
    // Field `impl` of the wrapper object (16-byte Swift object header, then the UIButtonConfiguration).
    void *wrapper = *(void **)result;
    if (!wrapper) return;
    id impl = (__bridge id)*(void **)((char *)wrapper + 16);
    if ([impl isKindOfClass:[UIButtonConfiguration class]])
        ((UIButtonConfiguration *)impl).cornerStyle = UIButtonConfigurationCornerStyleCapsule;
}

#define ENCORE_GLASS_FACTORY(function, mangledName, overlaySymbol)                                              \
    __attribute__((swiftcall, visibility("default"), used))                                                     \
    void function(void *__attribute__((swift_indirect_result)) result) __asm__("_" mangledName);                \
    __attribute__((swiftcall))                                                                                  \
    void function(void *__attribute__((swift_indirect_result)) result) { encoreCapsuleConfiguration(result, overlaySymbol); }

// Sym: Swift names of the iOS 27 factories; second string: the iOS 16 overlay factory they are built on.
ENCORE_GLASS_FACTORY(encoreConfigurationGlass, "$sSo8UIButtonC5UIKitE13ConfigurationV5glassAEyFZ",
                     "$sSo8UIButtonC5UIKitE13ConfigurationV4grayAEyFZ")
ENCORE_GLASS_FACTORY(encoreConfigurationProminentGlass, "$sSo8UIButtonC5UIKitE13ConfigurationV14prominentGlassAEyFZ",
                     "$sSo8UIButtonC5UIKitE13ConfigurationV6filledAEyFZ")
ENCORE_GLASS_FACTORY(encoreConfigurationClearGlass, "$sSo8UIButtonC5UIKitE13ConfigurationV10clearGlassAEyFZ",
                     "$sSo8UIButtonC5UIKitE13ConfigurationV5plainAEyFZ")
ENCORE_GLASS_FACTORY(encoreConfigurationProminentClearGlass, "$sSo8UIButtonC5UIKitE13ConfigurationV19prominentClearGlassAEyFZ",
                     "$sSo8UIButtonC5UIKitE13ConfigurationV6tintedAEyFZ")
