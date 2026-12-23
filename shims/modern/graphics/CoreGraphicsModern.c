// CoreGraphics / IOSurface / Accelerate additions the iOS 27 SwiftUI family imports (graphics seam).
//
// The iPhone X panel is SDR: every headroom query answers "no HDR content" exactly as iOS 27 does
// for ordinary SDR objects (content headroom 0.0 means "unknown" and keeps content out of tone
// mapping; EDR target headroom is 1.0). Semantics were read from the iOS 27 implementations
// (CGColorGetContentHeadroom, CGImageGetHeadroom, CGImageCopyHeadroomFromOriginal, ...).
#include <CoreFoundation/CoreFoundation.h>
#include <CoreGraphics/CoreGraphics.h>
#include <IOSurface/IOSurfaceRef.h>
#include <Accelerate/Accelerate.h>
#include <stdlib.h>
#include <string.h>

#pragma clang diagnostic ignored "-Wunguarded-availability-new"
#pragma clang diagnostic ignored "-Wavailability"
#pragma clang diagnostic ignored "-Wpointer-bool-conversion"

#define EXPORT __attribute__((visibility("default"), used))

// ---------------------------------------------------------------------------------------------
// Constants (values read from the iOS 27 cache)
// ---------------------------------------------------------------------------------------------
EXPORT const CFStringRef kCGImageCompressedSurfaceRequest = CFSTR("kCGImageCompressedSurfaceRequest");
EXPORT const CFStringRef kCGImageProviderBitmapInfo = CFSTR("kCGImageProviderBitmapInfo");
EXPORT const CFStringRef kCGImageProviderContentHeadroom = CFSTR("kCGImageProviderContentHeadroom");
EXPORT const CFStringRef kIOSurfaceContentHeadroom = CFSTR("IOSurfaceContentHeadroom");
// 0x409da2ae: the typical headroom of PQ/HLG content (1000 nits over 203 nits reference white).
EXPORT float kCGDefaultHDRImageContentHeadroom = 4.926108360290527f;

// ---------------------------------------------------------------------------------------------
// Color headroom
// ---------------------------------------------------------------------------------------------
// iOS 27 requires an extended-range or HDR space; iOS 16 has no headroom field on CGColor, so the
// headroom is dropped (content is SDR here) and any RGB space is accepted.
EXPORT CGColorRef CGColorCreateWithContentHeadroom(float headroom, CGColorSpaceRef space, CGFloat red, CGFloat green,
                                                   CGFloat blue, CGFloat alpha) {
    CGColorSpaceRef cs = space ? CGColorSpaceRetain(space) : CGColorSpaceCreateWithName(kCGColorSpaceExtendedSRGB);
    if (!cs) return NULL;
    if (CGColorSpaceGetModel(cs) != kCGColorSpaceModelRGB) {
        CGColorSpaceRelease(cs);
        return NULL;
    }
    CGFloat components[4] = {red, green, blue, alpha};
    CGColorRef color = CGColorCreate(cs, components);
    CGColorSpaceRelease(cs);
    (void)headroom;
    return color;
}

// 0.0f: unknown (what iOS 27 returns for any color created without a headroom).
EXPORT float CGColorGetContentHeadroom(CGColorRef color) {
    (void)color;
    return 0.0f;
}

// ---------------------------------------------------------------------------------------------
// Image headroom
// ---------------------------------------------------------------------------------------------
EXPORT float CGImageGetContentHeadroom(CGImageRef image) {
    (void)image;
    return 0.0f;
}

// bool CGImageGetHeadroom(CGImageRef, float *outHeadroom): true when the image carries headroom
// metadata. iOS 16 images never do.
EXPORT bool CGImageGetHeadroom(CGImageRef image, float *headroom) {
    (void)image;
    if (headroom) *headroom = 0.0f;
    return false;
}

// bool CGImageSetHeadroom(CGImageRef, float headroom, int kind): iOS 27 stores it in the image;
// there is no field to keep it here, so the request is accepted and dropped.
EXPORT bool CGImageSetHeadroom(CGImageRef image, float headroom, int kind) {
    (void)headroom;
    (void)kind;
    return image != NULL;
}

// bool CGImageCopyHeadroomFromOriginal(CGImageRef copy, CGImageRef original): iOS 27 returns false
// when the original has no headroom, which is always the case here.
EXPORT bool CGImageCopyHeadroomFromOriginal(CGImageRef copy, CGImageRef original) {
    (void)copy;
    (void)original;
    return false;
}

// ---------------------------------------------------------------------------------------------
// EDR target headroom (contexts)
// ---------------------------------------------------------------------------------------------
EXPORT bool CGContextSetEDRTargetHeadroom(CGContextRef context, float headroom) {
    (void)headroom;
    return context != NULL;
}

EXPORT float CGContextGetEDRTargetHeadroom(CGContextRef context) {
    (void)context;
    return 1.0f;
}

// float CGGStateGetEDRTargetHeadroom(CGGStateRef): internal gstate accessor.
EXPORT float CGGStateGetEDRTargetHeadroom(const void *gstate) {
    (void)gstate;
    return 1.0f;
}

// ---------------------------------------------------------------------------------------------
// Color space IDs: compact ids of the named spaces (1...32), the order is CGColorSpaceCreateWithID's
// creator table in iOS 27 CoreGraphics. Spaces iOS 16 cannot create answer NULL.
// ---------------------------------------------------------------------------------------------
static const char *const kColorSpaceNames[33] = {
    NULL,
    "kCGColorSpaceGenericGrayGamma2_2",   // 1
    "kCGColorSpaceExtendedGray",          // 2
    "kCGColorSpaceLinearGray",            // 3
    "kCGColorSpaceExtendedLinearGray",    // 4
    "kCGColorSpaceGenericLab",            // 5
    "kCGColorSpaceGenericXYZ",            // 6
    "kCGColorSpaceDisplayP3",             // 7
    "kCGColorSpaceExtendedDisplayP3",     // 8
    "kCGColorSpaceLinearDisplayP3",       // 9
    "kCGColorSpaceExtendedLinearDisplayP3", // 10
    "kCGColorSpaceDisplayP3_PQ",          // 11
    "kCGColorSpaceDisplayP3_HLG",         // 12
    "kCGColorSpaceDisplayP3_709OETF",     // 13
    "kCGColorSpaceAdobeRGB1998",          // 14
    "kCGColorSpaceSRGB",                  // 15
    "kCGColorSpaceExtendedSRGB",          // 16
    "kCGColorSpaceLinearSRGB",            // 17
    "kCGColorSpaceExtendedLinearSRGB",    // 18
    "kCGColorSpaceACESCGLinear",          // 19
    "kCGColorSpaceITUR_709",              // 20
    "kCGColorSpaceITUR_709_PQ",           // 21
    "kCGColorSpaceITUR_709_HLG",          // 22
    "kCGColorSpaceITUR_2020",             // 23
    "kCGColorSpaceLinearITUR_2020",       // 24
    "kCGColorSpaceExtendedITUR_2020",     // 25
    "kCGColorSpaceExtendedLinearITUR_2020", // 26
    "kCGColorSpaceITUR_2020_sRGBGamma",   // 27
    "kCGColorSpaceITUR_2100_PQ",          // 28
    "kCGColorSpaceITUR_2100_HLG",         // 29
    "kCGColorSpaceROMMRGB",               // 30
    "kCGColorSpaceDCIP3",                 // 31
    "kCGColorSpaceCoreMedia709",          // 32
};

EXPORT CGColorSpaceRef CGColorSpaceCreateWithID(uint32_t identifier) {
    if (identifier < 1 || identifier > 32) return NULL;
    CFStringRef name = CFStringCreateWithCString(kCFAllocatorDefault, kColorSpaceNames[identifier], kCFStringEncodingUTF8);
    CGColorSpaceRef space = name ? CGColorSpaceCreateWithName(name) : NULL;
    if (name) CFRelease(name);
    return space;
}

// 0 for spaces that are not one of the 32 named ones.
EXPORT uint32_t CGColorSpaceGetID(CGColorSpaceRef space) {
    if (!space) return 0;
    CFStringRef name = CGColorSpaceCopyName(space);
    if (!name) return 0;
    uint32_t identifier = 0;
    for (uint32_t i = 1; i <= 32 && !identifier; i++) {
        CFStringRef candidate = CFStringCreateWithCString(kCFAllocatorDefault, kColorSpaceNames[i], kCFStringEncodingUTF8);
        if (candidate && CFEqual(candidate, name)) identifier = i;
        if (candidate) CFRelease(candidate);
    }
    CFRelease(name);
    return identifier;
}

// The color space an IOSurface is tagged with: kIOSurfaceColorSpace property list, or the compact
// "IOSurfaceColorSpaceID" number when present (as in iOS 27).
EXPORT CGColorSpaceRef CGColorSpaceCopyFromIOSurface(IOSurfaceRef surface) {
    if (!surface) return NULL;
    CFTypeRef idValue = IOSurfaceCopyValue(surface, CFSTR("IOSurfaceColorSpaceID"));
    if (idValue) {
        CGColorSpaceRef space = NULL;
        uint32_t identifier = 0;
        if (CFGetTypeID(idValue) == CFNumberGetTypeID()) CFNumberGetValue(idValue, kCFNumberSInt32Type, &identifier);
        space = CGColorSpaceCreateWithID(identifier);
        CFRelease(idValue);
        if (space) return space;
    }
    CFTypeRef plist = IOSurfaceCopyValue(surface, CFSTR("IOSurfaceColorSpace"));
    CGColorSpaceRef space = plist ? CGColorSpaceCreateWithPropertyList(plist) : NULL;
    if (plist) CFRelease(plist);
    return space;
}

// ---------------------------------------------------------------------------------------------
// Paths
// ---------------------------------------------------------------------------------------------
// Primitive (rect/ellipse/rounded-rect) paths: iOS 16 does not track the kind, answer "generic".
EXPORT bool CGPathIsPrimitive(CGPathRef path) {
    (void)path;
    return false;
}

// CGPathRef CGPathCreateWithContinuousRoundedRect(const CGAffineTransform *, CGRect, cornerWidth,
// cornerHeight): squircle corners in iOS 27, circular corners here.
EXPORT CGPathRef CGPathCreateWithContinuousRoundedRect(const CGAffineTransform *transform, CGRect rect, CGFloat cornerWidth,
                                                       CGFloat cornerHeight) {
    CGRect r = CGRectStandardize(rect);
    cornerWidth = cornerWidth < 0 ? 0 : cornerWidth;
    cornerHeight = cornerHeight < 0 ? 0 : cornerHeight;
    if (cornerWidth > r.size.width * 0.5) cornerWidth = r.size.width * 0.5;
    if (cornerHeight > r.size.height * 0.5) cornerHeight = r.size.height * 0.5;
    return CGPathCreateWithRoundedRect(r, cornerWidth, cornerHeight, transform);
}

// ---------------------------------------------------------------------------------------------
// vImage: separable convolution on interleaved ARGB8888 via per-channel Planar8 passes.
// Signature as iOS 27 vImageSepConvolve_ARGB8888 (float kernels, one background pixel, the
// bias applies per channel).
// ---------------------------------------------------------------------------------------------
EXPORT vImage_Error vImageSepConvolve_ARGB8888(const vImage_Buffer *src, const vImage_Buffer *dest, void *tempBuffer,
                                               vImagePixelCount srcOffsetToROI_X, vImagePixelCount srcOffsetToROI_Y,
                                               const float *kernelX, uint32_t kernelX_width, const float *kernelY,
                                               uint32_t kernelY_width, float bias, const Pixel_8888 backgroundColor,
                                               vImage_Flags flags) {
    (void)tempBuffer;
    if (!src || !dest) return kvImageNullPointerArgument;
    vImage_Flags passFlags = flags & ~(vImage_Flags)kvImageGetTempBufferSize;
    if (flags & kvImageGetTempBufferSize) {
        vImage_Buffer plane = {NULL, src->height, src->width, src->width};
        return (vImage_Error)vImageSepConvolve_Planar8(&plane, &plane, NULL, srcOffsetToROI_X, srcOffsetToROI_Y, kernelX,
                                                       kernelX_width, kernelY, kernelY_width, bias, 0, flags);
    }
    Pixel_8888 zero = {0, 0, 0, 0};
    const uint8_t *bg = backgroundColor ? backgroundColor : zero;
    vImage_Buffer sp[4], dp[4];
    vImage_Error error = kvImageNoError;
    int allocated = 0;
    for (int i = 0; i < 4; i++) {
        sp[i] = (vImage_Buffer){malloc(src->width * src->height ?: 1), src->height, src->width, src->width};
        dp[i] = (vImage_Buffer){malloc(dest->width * dest->height ?: 1), dest->height, dest->width, dest->width};
        if (!sp[i].data || !dp[i].data) {
            error = kvImageMemoryAllocationError;
            allocated = i + 1;
            goto done;
        }
    }
    allocated = 4;
    error = vImageConvert_ARGB8888toPlanar8(src, &sp[0], &sp[1], &sp[2], &sp[3], kvImageDoNotTile);
    if (error != kvImageNoError) goto done;
    for (int i = 0; i < 4 && error >= kvImageNoError; i++) {
        error = vImageSepConvolve_Planar8(&sp[i], &dp[i], NULL, srcOffsetToROI_X, srcOffsetToROI_Y, kernelX, kernelX_width,
                                          kernelY, kernelY_width, bias, bg[i], passFlags);
    }
    if (error < kvImageNoError) goto done;
    error = vImageConvert_Planar8toARGB8888(&dp[0], &dp[1], &dp[2], &dp[3], dest, kvImageDoNotTile);
done:
    for (int i = 0; i < allocated; i++) {
        free(sp[i].data);
        free(dp[i].data);
    }
    return error;
}

// ---------------------------------------------------------------------------------------------
// libsystem_eligibility: os_eligibility_get_domain_answer(domain, &answer, &source, &context, ?).
// No eligibility daemon here; iOS 27's own failure path answers 1 ("not eligible"), source 0,
// no context, which keeps every eligibility-gated feature off.
// ---------------------------------------------------------------------------------------------
EXPORT int os_eligibility_get_domain_answer(uint64_t domain, uint64_t *answer, uint64_t *source, void **context, uint64_t reserved) {
    (void)domain;
    (void)reserved;
    if (answer) *answer = 1;
    if (source) *source = 0;
    if (context) *context = NULL;
    return 0;
}
