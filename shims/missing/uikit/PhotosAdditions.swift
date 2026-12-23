// The Swift forms of PHPhotoLibrary's identifier mapping methods, over the iOS 15 Objective-C methods.
// Also PHChange.changeDetails(for:), which newer SDKs once exported from libswiftPhotos.
import Foundation

// PHPhotosErrorIdentifierNotFound
private var notFound: NSError { NSError(domain: "PHPhotosErrorDomain", code: 3201) }

extension PHPhotoLibrary {
    public func cloudIdentifierMappings(
        forLocalIdentifiers localIdentifiers: [String]
    ) -> [String: Result<PHCloudIdentifier, any Error>] {
        encoreCloudMappings(localIdentifiers).mapValues { mapping in
            if let identifier = mapping.cloudIdentifier { return .success(identifier) }
            return .failure(mapping.error ?? notFound)
        }
    }

    public func localIdentifierMappings(
        for cloudIdentifiers: [PHCloudIdentifier]
    ) -> [PHCloudIdentifier: Result<String, any Error>] {
        encoreLocalMappings(cloudIdentifiers).mapValues { mapping in
            if let identifier = mapping.localIdentifier { return .success(identifier) }
            return .failure(mapping.error ?? notFound)
        }
    }
}

extension PHChange {
    public func changeDetails<T: PHObject>(for fetchResult: PHFetchResult<T>) -> PHFetchResultChangeDetails<T>? {
        // The Objective-C classes are generic in name only, so the casts change nothing at run time.
        let details = encoreChangeDetails(unsafeBitCast(fetchResult, to: PHFetchResult<AnyObject>.self))
        return unsafeBitCast(details, to: PHFetchResultChangeDetails<T>?.self)
    }
}
