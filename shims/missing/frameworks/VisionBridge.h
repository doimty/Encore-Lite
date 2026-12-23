// Plain C/Objective-C surface between Vision.swift (which declares the newer
// Swift API under the Vision ABI name) and iOS 16's VNRecognizeTextRequest.
#import <CoreGraphics/CoreGraphics.h>
#import <CoreVideo/CoreVideo.h>
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface EncoreTextCandidate : NSObject
@property (nonatomic, copy) NSString *string;
@property (nonatomic) float confidence;
@end

@interface EncoreTextLine : NSObject
@property (nonatomic, copy) NSArray<EncoreTextCandidate *> *candidates;
@property (nonatomic, copy) NSUUID *uuid;
@property (nonatomic) float confidence;
@property (nonatomic) CGPoint topLeft;
@property (nonatomic) CGPoint topRight;
@property (nonatomic) CGPoint bottomLeft;
@property (nonatomic) CGPoint bottomRight;
@end

@interface EncoreTextSettings : NSObject
@property (nonatomic) BOOL fast;
@property (nonatomic) BOOL usesLanguageCorrection;
@property (nonatomic) BOOL automaticallyDetectsLanguage;
@property (nonatomic) float minimumTextHeight;
@property (nonatomic, copy) NSArray<NSString *> *languages;
@property (nonatomic, copy) NSArray<NSString *> *customWords;
@property (nonatomic) CGRect regionOfInterest;
@end

@interface EncoreTextRecognizer : NSObject
+ (NSArray<NSString *> *)supportedLanguagesFast:(BOOL)fast;
+ (nullable NSArray<EncoreTextLine *> *)linesInImage:(nullable CGImageRef)image
                                         pixelBuffer:(nullable CVPixelBufferRef)pixelBuffer
                                         orientation:(uint32_t)orientation
                                            settings:(EncoreTextSettings *)settings
                                               error:(NSError **)error;
@end

NS_ASSUME_NONNULL_END
