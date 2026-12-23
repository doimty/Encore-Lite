// iOS 16 MetricKit payloads lack the iOS 17 process and power fields.
// Use current app context as a fallback where historical data is unavailable.
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <dlfcn.h>

static bool lowPowerMode(id self, SEL cmd) {
    return NSProcessInfo.processInfo.lowPowerModeEnabled;
}
static bool testFlight(id self, SEL cmd) {
    NSString *receipt = NSBundle.mainBundle.appStoreReceiptURL.lastPathComponent;
    return [receipt isEqualToString:@"sandboxReceipt"] &&
           ![NSBundle.mainBundle pathForResource:@"embedded" ofType:@"mobileprovision"];
}
static pid_t processID(id self, SEL cmd) {
    // A delayed diagnostic may be from a different process launch.
    return 0;
}
static NSString *bundleID(id self, SEL cmd) {
    return NSBundle.mainBundle.bundleIdentifier ?: @"";
}

static id unavailableDetail(id self, SEL cmd) {
    return nil;
}

__attribute__((constructor))
static void installMetricMetadata(void) {
    Class cls = objc_getClass("MXMetaData");
    if (!cls) {
        if (!dlopen("/System/Library/Frameworks/MetricKit.framework/MetricKit", RTLD_LAZY | RTLD_LOCAL)) return;
        cls = objc_getClass("MXMetaData");
    }
    // Both details are nullable. Older reports did not record them.
    Class diagnostic = objc_getClass("MXDiagnostic");
    Class crash = objc_getClass("MXCrashDiagnostic");
    if (diagnostic) class_addMethod(diagnostic, sel_registerName("signpostData"), (IMP)unavailableDetail, "@@:");
    if (crash) class_addMethod(crash, sel_registerName("exceptionReason"), (IMP)unavailableDetail, "@@:");
    if (!cls) return;
    // class_addMethod leaves the original method in place if already implemented.
    class_addMethod(cls, sel_registerName("lowPowerModeEnabled"), (IMP)lowPowerMode, "B@:");
    class_addMethod(cls, sel_registerName("isTestFlightApp"), (IMP)testFlight, "B@:");
    class_addMethod(cls, sel_registerName("pid"), (IMP)processID, "i@:");
    class_addMethod(cls, sel_registerName("bundleIdentifier"), (IMP)bundleID, "@@:");
}
