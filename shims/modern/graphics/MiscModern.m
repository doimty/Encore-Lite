// Small additions the iOS 27 SwiftUI family imports from system libraries that are missing or older
// on iOS 16 (graphics seam): string constants (values read from the iOS 27 cache), two C functions,
// and inert classes for Metal 4 / WebKit extension types that only code paths
// SwiftUI keeps disabled on this device would touch (Liquid Glass shaders, WKWebExtension).
#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <objc/runtime.h>

#define ENCORE_EXPORT __attribute__((visibility("default"), used))

// ---------------------------------------------------------------------------------------------
// Constants
// ---------------------------------------------------------------------------------------------
ENCORE_EXPORT NSString *const AXSSwitchControlMenuItemDeviceSysdiagnose = @"Sysdiagnose";                        // AXCoreUtilities
ENCORE_EXPORT NSString *const AFTextContentTypeCreditCardExpirationYear = @"cc-exp-year";                        // AutoFillCore
ENCORE_EXPORT NSString *const kCMContinuityCaptureManualFramingZoomFactorConstantsKey_MaxValue = @"MaxValue";    // CMCapture
ENCORE_EXPORT NSString *const kFigPlaylistAlternateKey_AudioGroupIsSynthesized = @"FBPAEK_AudioGroupIsSynthesized"; // CoreMedia
ENCORE_EXPORT NSString *const PKAnalyticsReportPeerPaymentReceiptErrorReceiptNotFound = @"receiptNotFound";      // PassKitCore
ENCORE_EXPORT NSString *const WBSWebExtensionDidChangeEnabledStateInPrivateBrowsingNotification =               // SafariShared
    @"com.apple.Safari.WebExtensionDidChangeEnabledStateInPrivateBrowsingNotification";
ENCORE_EXPORT NSString *const UISSystemReferenceAngleAffectedContextIDsKey = @"UISSystemReferenceAngleAffectedContextIDsKey"; // UIKitServices
ENCORE_EXPORT NSString *const UISSystemReferenceAngleChangedNotification = @"UISSystemReferenceAngleChangedNotification";
ENCORE_EXPORT NSString *const UACreateUserActivityDataDoNotEncodeFileURLs = @"UACreateUserActivityDataDoNotEncodeFileURLs"; // UserActivity
ENCORE_EXPORT NSString *const kCTTextScaleRatioAttributeName = @"NSTextScaleRatio";                              // CoreText
ENCORE_EXPORT NSString *const kCTTextScaleStaticWeightMatchingAttributeName = @"NSTextScaleStaticWeightMatching";

// ---------------------------------------------------------------------------------------------
// Functions
// ---------------------------------------------------------------------------------------------
// Assistive Access (iOS 17+) never runs on iOS 16.
ENCORE_EXPORT BOOL AXAssistiveAccessEnabled(void) { return NO; }

// CGFloat UISSystemReferenceAngleForContextID(uint32_t contextID): the angle (degrees) the system
// rotated the context by; the iOS 16 render server reports none.
ENCORE_EXPORT CGFloat UISSystemReferenceAngleForContextID(uint32_t contextID) {
    (void)contextID;
    return 0;
}

// ---------------------------------------------------------------------------------------------
// Inert classes: a bag of properties. Any setX:/getX is accepted (stored for the getter), so code
// that configures a descriptor and gets nothing useful back keeps running.
// ---------------------------------------------------------------------------------------------
@interface EncoreInertObject : NSObject <NSCopying>
@end

@implementation EncoreInertObject {
    NSMutableDictionary<NSString *, id> *_values;
}
- (id)copyWithZone:(NSZone *)zone {
    EncoreInertObject *copy = [[[self class] allocWithZone:zone] init];
    if (copy) copy->_values = [_values mutableCopy];
    return copy;
}
- (NSMethodSignature *)methodSignatureForSelector:(SEL)selector {
    NSMethodSignature *known = [super methodSignatureForSelector:selector];
    if (known) return known;
    NSString *name = NSStringFromSelector(selector);
    NSUInteger colons = [[name componentsSeparatedByString:@":"] count] - 1;
    if (colons == 0) return [NSMethodSignature signatureWithObjCTypes:"@@:"];
    NSMutableString *types = [NSMutableString stringWithString:@"v@:"];
    for (NSUInteger i = 0; i < colons; i++) [types appendString:@"@"];
    return [NSMethodSignature signatureWithObjCTypes:types.UTF8String];
}
- (void)forwardInvocation:(NSInvocation *)invocation {
    NSString *name = NSStringFromSelector(invocation.selector);
    if (!_values) _values = [NSMutableDictionary dictionary];
    if ([name hasPrefix:@"set"] && [name hasSuffix:@":"] && name.length > 4) {
        id value = nil;
        if (invocation.methodSignature.numberOfArguments > 2) [invocation getArgument:&value atIndex:2];
        NSString *key = [[[name substringWithRange:NSMakeRange(3, 1)] lowercaseString] stringByAppendingString:[name substringWithRange:NSMakeRange(4, name.length - 5)]];
        if (value) _values[key] = value; else [_values removeObjectForKey:key];
    } else if ([name rangeOfString:@":"].location == NSNotFound) {
        id value = _values[name];
        [invocation setReturnValue:&value];
    }
}
@end

// Metal 4 and residency descriptors (Metal on iOS 16 has none): DesignLibrary's Siri-wave renderer,
// which SwiftUI does not reach with Liquid Glass disabled.
@interface MTL4ArgumentTableDescriptor : EncoreInertObject
@end
@implementation MTL4ArgumentTableDescriptor
@end
@interface MTL4CompilerDescriptor : EncoreInertObject
@end
@implementation MTL4CompilerDescriptor
@end
@interface MTL4ComputePipelineDescriptor : EncoreInertObject
@end
@implementation MTL4ComputePipelineDescriptor
@end
@interface MTL4LibraryFunctionDescriptor : EncoreInertObject
@end
@implementation MTL4LibraryFunctionDescriptor
@end
@interface MTLResidencySetDescriptor : EncoreInertObject
@end
@implementation MTLResidencySetDescriptor
@end

// WebKit 18.4: web extension controller (SwiftUI WebView). Stub; nothing registers extensions here.
@interface WKWebExtensionController : EncoreInertObject
@end
@implementation WKWebExtensionController
@end
