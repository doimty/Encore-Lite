// Data constants and small C functions newer than iOS 16. Foundation only, so no framework is linked.
#import <Foundation/Foundation.h>

#define EXPORT __attribute__((visibility("default"), used))

// AVFAudio. No iOS 16 route ever reports this port type, so it matches nothing.
EXPORT NSString *const AVAudioSessionPortContinuityMicrophone = @"ContinuityMicrophone";
// AVFoundation. iOS 16's AVURLAsset honours the same option under its earlier private key.
EXPORT NSString *const AVURLAssetOverrideMIMETypeKey = @"AVURLAssetOutOfBandMIMETypeKey";
// BackgroundAssets (the service does not exist here; only the domain is compared against).
EXPORT NSString *const BAErrorDomain = @"BAErrorDomain";

// UIKit accessibility.
EXPORT NSString *const UIAccessibilityPriorityHigh = @"UIAccessibilityPriorityHigh";
EXPORT NSString *const UIAccessibilityPriorityLow = @"UIAccessibilityPriorityLow";
EXPORT NSString *const UIAccessibilitySpeechAttributeAnnouncementPriority =
    @"UIAccessibilitySpeechAttributeAnnouncementPriority";
// A toggle button is announced as a button (UIAccessibilityTraitButton).
EXPORT const uint64_t UIAccessibilityTraitToggleButton = 1;

// Text styles and content types. UIFontTextStyleExtraLargeTitle keeps its own string (apps key dictionaries by
// style, so it must differ from LargeTitle); UIKitClasses.m makes the font lookups answer with LargeTitle.
EXPORT NSString *const UIFontTextStyleExtraLargeTitle = @"UICTFontTextStyleExtraLargeTitle";
EXPORT NSString *const UITextContentTypeCreditCardExpiration = @"cc-exp";
EXPORT NSString *const UITextContentTypeCreditCardExpirationMonth = @"cc-exp-month";
EXPORT NSString *const UITextContentTypeCreditCardExpirationYear = @"cc-exp-year";
EXPORT NSString *const UITextContentTypeCreditCardSecurityCode = @"cc-csc";

// Accessibility: Assistive Access does not exist on iOS 16.
EXPORT BOOL AXAssistiveAccessEnabled(void) { return NO; }

// CoreML: an A11's Neural Engine is not available to Core ML apps, so no compute device objects are listed.
EXPORT NSArray *MLAllComputeDevices(void) { return @[]; }

// Network: NWPath.UnsatisfiedReason.vpnInactive. The fifth case of the resilient enum; iOS 16 never produces it.
EXPORT const uint32_t encoreVPNInactive __asm__("_$s7Network6NWPathV17UnsatisfiedReasonO11vpnInactiveyA2EmFWC") = 4;
