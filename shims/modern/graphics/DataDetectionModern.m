// DataDetector.Match.originalResult (Swift getter returning the ObjC class DDScannerResult?). The
// Swift module DataDetection (shims/modern/swift/DataDetection) cannot name DDScannerResult (a private
// ObjC class without a header in the SDK), so the getter is emitted here with the exact Swift symbol
// and calling convention (self, a resilient struct, by address in the context register) and forwards
// to a Swift helper that returns the stored object (+1) or NULL.
#import <Foundation/Foundation.h>

#define SWIFTCC __attribute__((swiftcall))
#define SWIFT_SELF __attribute__((swift_context))

extern void *encore_dd_match_original_result(const void *match);

SWIFTCC __attribute__((visibility("default"), used)) void *EncoreDataDetectorMatchOriginalResult(SWIFT_SELF const void *match)
    __asm__("_$s13DataDetection0A8DetectorO5MatchV14originalResultSo09DDScannerF0CSgvg");
SWIFTCC void *EncoreDataDetectorMatchOriginalResult(SWIFT_SELF const void *match) {
    return encore_dd_match_original_result(match);
}
