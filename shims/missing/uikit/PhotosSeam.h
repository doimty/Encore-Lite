// Declarations for PhotosAdditions.swift (module Photos; the SDK's Photos is not imported). The classes are
// looked up at run time, so this library does not link Photos.
#import <Foundation/Foundation.h>
NS_ASSUME_NONNULL_BEGIN

__attribute__((objc_runtime_visible))
@interface PHObject : NSObject
@end
__attribute__((objc_runtime_visible))
@interface PHFetchResult<__covariant ObjectType> : NSObject
@end
__attribute__((objc_runtime_visible))
@interface PHFetchResultChangeDetails<ObjectType> : NSObject
@end
__attribute__((objc_runtime_visible))
@interface PHChange : NSObject
- (nullable PHFetchResultChangeDetails *)changeDetailsForFetchResult:(PHFetchResult *)result
    NS_SWIFT_NAME(encoreChangeDetails(_:));
@end
__attribute__((objc_runtime_visible))
@interface PHCloudIdentifier : NSObject
@end
__attribute__((objc_runtime_visible))
@interface PHCloudIdentifierMapping : NSObject
@property (nonatomic, readonly, nullable) PHCloudIdentifier *cloudIdentifier;
@property (nonatomic, readonly, nullable) NSError *error;
@end
__attribute__((objc_runtime_visible))
@interface PHLocalIdentifierMapping : NSObject
@property (nonatomic, readonly, nullable) NSString *localIdentifier;
@property (nonatomic, readonly, nullable) NSError *error;
@end
__attribute__((objc_runtime_visible))
@interface PHPhotoLibrary : NSObject
- (NSDictionary<NSString *, PHCloudIdentifierMapping *> *)cloudIdentifierMappingsForLocalIdentifiers:
    (NSArray<NSString *> *)identifiers NS_SWIFT_NAME(encoreCloudMappings(_:));
- (NSDictionary<PHCloudIdentifier *, PHLocalIdentifierMapping *> *)localIdentifierMappingsForCloudIdentifiers:
    (NSArray<PHCloudIdentifier *> *)identifiers NS_SWIFT_NAME(encoreLocalMappings(_:));
@end

NS_ASSUME_NONNULL_END
