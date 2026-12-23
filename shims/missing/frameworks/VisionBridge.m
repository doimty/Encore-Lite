#import <Vision/Vision.h>
#import <dlfcn.h>
#import <objc/runtime.h>
#import "VisionBridge.h"

// iOS 17 symbology. iOS 16 has no MSI Plessey detector.
NSString *const VNBarcodeSymbologyMSIPlessey = @"VNBarcodeSymbologyMSIPlessey";

@implementation EncoreTextCandidate
@end
@implementation EncoreTextLine
@end
@implementation EncoreTextSettings
@end

// Looked up at run time so loading this library never needs Vision.
static Class EncoreVisionClass(NSString *name) {
    Class found = NSClassFromString(name);
    if (!found) {
        dlopen("/System/Library/Frameworks/Vision.framework/Vision", RTLD_NOW);
        found = NSClassFromString(name);
    }
    return found;
}

static NSError *EncoreVisionError(NSString *reason) {
    // VNErrorDomain / VNErrorUnsupportedRequest
    return [NSError errorWithDomain:@"com.apple.Vision" code:19
                           userInfo:@{NSLocalizedDescriptionKey: reason}];
}

@implementation EncoreTextRecognizer

+ (NSArray<NSString *> *)supportedLanguagesFast:(BOOL)fast {
    VNRecognizeTextRequest *request = [[EncoreVisionClass(@"VNRecognizeTextRequest") alloc] init];
    request.recognitionLevel = fast ? VNRequestTextRecognitionLevelFast : VNRequestTextRecognitionLevelAccurate;
    return [request supportedRecognitionLanguagesAndReturnError:NULL] ?: @[];
}

+ (NSArray<EncoreTextLine *> *)linesInImage:(CGImageRef)image
                                pixelBuffer:(CVPixelBufferRef)pixelBuffer
                                orientation:(uint32_t)orientation
                                   settings:(EncoreTextSettings *)settings
                                      error:(NSError **)error {
    VNRecognizeTextRequest *request = [[EncoreVisionClass(@"VNRecognizeTextRequest") alloc] init];
    Class handlerClass = EncoreVisionClass(@"VNImageRequestHandler");
    if (!request || !handlerClass || (!image && !pixelBuffer)) {
        if (error) *error = EncoreVisionError(@"Text recognition is unavailable");
        return nil;
    }
    request.recognitionLevel = settings.fast ? VNRequestTextRecognitionLevelFast
                                             : VNRequestTextRecognitionLevelAccurate;
    request.usesLanguageCorrection = settings.usesLanguageCorrection;
    request.automaticallyDetectsLanguage = settings.automaticallyDetectsLanguage;
    if (settings.minimumTextHeight > 0) request.minimumTextHeight = settings.minimumTextHeight;
    if (settings.languages.count) request.recognitionLanguages = settings.languages;
    if (settings.customWords.count) request.customWords = settings.customWords;
    request.regionOfInterest = settings.regionOfInterest;

    VNImageRequestHandler *handler = image
        ? [[handlerClass alloc] initWithCGImage:image orientation:orientation options:@{}]
        : [[handlerClass alloc] initWithCVPixelBuffer:pixelBuffer orientation:orientation options:@{}];
    if (![handler performRequests:@[request] error:error]) return nil;

    NSMutableArray<EncoreTextLine *> *lines = [NSMutableArray array];
    for (VNRecognizedTextObservation *observation in request.results) {
        EncoreTextLine *line = [[EncoreTextLine alloc] init];
        NSMutableArray<EncoreTextCandidate *> *candidates = [NSMutableArray array];
        for (VNRecognizedText *text in [observation topCandidates:10]) {
            EncoreTextCandidate *candidate = [[EncoreTextCandidate alloc] init];
            candidate.string = text.string;
            candidate.confidence = text.confidence;
            [candidates addObject:candidate];
        }
        line.candidates = candidates;
        line.uuid = observation.uuid;
        line.confidence = observation.confidence;
        line.topLeft = observation.topLeft;
        line.topRight = observation.topRight;
        line.bottomLeft = observation.bottomLeft;
        line.bottomRight = observation.bottomRight;
        [lines addObject:line];
    }
    return lines;
}

@end

// iOS 16 fails a whole barcode request if it names a symbology it does not
// know. Drop the one added above when other symbologies remain.
static void (*encoreSetSymbologies)(id, SEL, NSArray *);

static void EncoreSetSymbologies(id self, SEL command, NSArray *symbologies) {
    NSMutableArray *known = [symbologies mutableCopy];
    [known removeObject:@"VNBarcodeSymbologyMSIPlessey"];
    encoreSetSymbologies(self, command, known.count ? known : symbologies);
}

// iOS 17's mask observation. iOS 16 has no request that produces one; these
// only attach if the class exists, and report failure instead of crashing.
static NSIndexSet *EncoreAllInstances(id self, SEL command) {
    return [NSIndexSet indexSet];
}

static CVPixelBufferRef EncoreMaskedImage(id self, SEL command, NSIndexSet *instances, id requestHandler,
                                          BOOL cropped, NSError **error) {
    if (error) *error = EncoreVisionError(@"Instance masking is unavailable on this system");
    return NULL;
}

__attribute__((constructor)) static void EncoreInstallVisionMethods(void) {
    Class barcodes = objc_getClass("VNDetectBarcodesRequest");
    Method setter = barcodes ? class_getInstanceMethod(barcodes, sel_registerName("setSymbologies:")) : NULL;
    if (setter) {
        encoreSetSymbologies = (void *)method_getImplementation(setter);
        method_setImplementation(setter, (IMP)EncoreSetSymbologies);
    }
    Class mask = objc_getClass("VNInstanceMaskObservation");
    if (mask) {
        class_addMethod(mask, sel_registerName("allInstances"), (IMP)EncoreAllInstances, "@@:");
        class_addMethod(mask, sel_registerName(
            "generateMaskedImageOfInstances:fromRequestHandler:croppedToInstancesExtent:error:"),
            (IMP)EncoreMaskedImage, "^{__CVBuffer=}@:@@B^@");
    }
}
