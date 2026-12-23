// iOS 16's Objective-C PhotosUI classes, declared by hand: the SDK's PhotosUI Swift overlay would collide with the
// compatibility library's own PHPickerFilter/Configuration/Result types. Looked up at run time.
#import <UIKit/UIKit.h>
NS_ASSUME_NONNULL_BEGIN

__attribute__((objc_runtime_visible))
@interface PHPickerViewController : UIViewController
- (instancetype)initWithConfiguration:(id)configuration NS_SWIFT_NAME(init(encoreConfiguration:));
@property (nonatomic, weak, nullable) id delegate NS_SWIFT_NAME(nativeDelegate);
@end

__attribute__((objc_runtime_visible)) NS_SWIFT_NAME(EncoreNativeLibrary)
@interface PHPhotoLibrary : NSObject
+ (instancetype)sharedPhotoLibrary NS_SWIFT_NAME(shared());
@end

__attribute__((objc_runtime_visible)) NS_SWIFT_NAME(EncoreNativeFilter)
@interface PHPickerFilter : NSObject
@property (class, nonatomic, readonly) PHPickerFilter *imagesFilter;
@property (class, nonatomic, readonly) PHPickerFilter *videosFilter;
@property (class, nonatomic, readonly) PHPickerFilter *livePhotosFilter;
@property (class, nonatomic, readonly) PHPickerFilter *screenshotsFilter;
@property (class, nonatomic, readonly) PHPickerFilter *screenRecordingsFilter;
+ (PHPickerFilter *)anyFilterMatchingSubfilters:(NSArray<PHPickerFilter *> *)filters NS_SWIFT_NAME(anyOf(_:));
+ (PHPickerFilter *)allFilterMatchingSubfilters:(NSArray<PHPickerFilter *> *)filters NS_SWIFT_NAME(allOf(_:));
+ (PHPickerFilter *)notFilterOfSubfilter:(PHPickerFilter *)filter NS_SWIFT_NAME(notOf(_:));
@end

__attribute__((objc_runtime_visible)) NS_SWIFT_NAME(EncoreNativeConfiguration)
@interface PHPickerConfiguration : NSObject
- (instancetype)initWithPhotoLibrary:(PHPhotoLibrary *)library;
@property (nonatomic) NSInteger selectionLimit;
@property (nonatomic, strong, nullable) PHPickerFilter *filter;
@property (nonatomic) NSInteger preferredAssetRepresentationMode;
@property (nonatomic) NSInteger selection;
@property (nonatomic, copy) NSArray<NSString *> *preselectedAssetIdentifiers;
@end

NS_ASSUME_NONNULL_END
