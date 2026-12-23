// PhotosUI members missing from the compatibility library's PhotosUI: the picker itself (init(configuration:) and
// the Swift delegate setter, over iOS 16's Objective-C picker) and three filters.
import UIKit
import ObjectiveC
import EncorePhotosUI

// PHPickerFilter._kind as the prebuilt module numbers it; 6 and 7 are added here.
private enum Kind {
    static let any: UInt8 = 0, images: UInt8 = 1, videos: UInt8 = 2, livePhotos: UInt8 = 3
    static let all: UInt8 = 4, not: UInt8 = 5, screenshots: UInt8 = 6, screenRecordings: UInt8 = 7
}

extension PHPickerFilter {
    public static var encoreLivePhotos: PHPickerFilter {
        @_silgen_name("$s8PhotosUI14PHPickerFilterV04liveA0ACvgZ")
        get { PHPickerFilter(Kind.livePhotos) }
    }
    public static var encoreScreenshots: PHPickerFilter {
        @_silgen_name("$s8PhotosUI14PHPickerFilterV11screenshotsACvgZ")
        get { PHPickerFilter(Kind.screenshots) }
    }
    public static var encoreScreenRecordings: PHPickerFilter {
        @_silgen_name("$s8PhotosUI14PHPickerFilterV16screenRecordingsACvgZ")
        get { PHPickerFilter(Kind.screenRecordings) }
    }
}

private func native(_ filter: PHPickerFilter) -> EncoreNativeFilter? {
    let children = { filter._children.compactMap(native) }
    switch filter._kind {
    case Kind.any: let parts = children(); return parts.isEmpty ? nil : EncoreNativeFilter.anyOf(parts)
    case Kind.images: return EncoreNativeFilter.images
    case Kind.videos: return EncoreNativeFilter.videos
    case Kind.livePhotos: return EncoreNativeFilter.livePhotos
    case Kind.all: let parts = children(); return parts.isEmpty ? nil : EncoreNativeFilter.allOf(parts)
    case Kind.not: return children().first.map { EncoreNativeFilter.notOf($0) }
    case Kind.screenshots: return EncoreNativeFilter.screenshots
    case Kind.screenRecordings: return EncoreNativeFilter.screenRecordings
    default: return nil
    }
}

@_silgen_name("$sSo22PHPickerViewControllerC8PhotosUIE13configurationAbC0A13ConfigurationV_tcfC")
public func encorePickerMake(_ configuration: __owned PHPickerConfiguration) -> PHPickerViewController {
    // With the shared library the results carry asset identifiers; the picker needs no photo access for it.
    let made = EncoreNativeConfiguration(photoLibrary: EncoreNativeLibrary.shared())
    made.selectionLimit = configuration.selectionLimit
    if let filter = configuration.filter { made.filter = native(filter) }
    switch configuration.preferredAssetRepresentationMode {
    case .current: made.preferredAssetRepresentationMode = 1
    case .compatible: made.preferredAssetRepresentationMode = 2
    default: made.preferredAssetRepresentationMode = 0
    }
    switch configuration.selection {
    case .ordered, .continuousAndOrdered: made.selection = 1
    default: made.selection = 0
    }
    let preselected = configuration.preselectedAssetIdentifiers
    if !preselected.isEmpty { made.preselectedAssetIdentifiers = preselected }
    return PHPickerViewController(encoreConfiguration: made)
}

private final class PickerAdapter: NSObject {
    weak var target: (any PHPickerViewControllerDelegate)?

    @objc(picker:didFinishPicking:)
    func picker(_ picker: PHPickerViewController, didFinishPicking results: NSArray) {
        guard let target else { picker.dismiss(animated: true); return }
        let converted: [PHPickerResult] = results.compactMap { element in
            let result = element as AnyObject
            guard let provider = result.value(forKey: "itemProvider") as? NSItemProvider else { return nil }
            return PHPickerResult(itemProvider: provider,
                                  assetIdentifier: result.value(forKey: "assetIdentifier") as? String)
        }
        target.picker(picker, didFinishPicking: converted)
    }
}

private let adapterKey = UnsafeMutableRawPointer.allocate(byteCount: 1, alignment: 1)

extension PHPickerViewController {
    @_silgen_name("$sSo22PHPickerViewControllerC8PhotosUIE8delegateAC0abC8Delegate_pSgvs")
    public func encoreSetDelegate(_ delegate: __owned (any PHPickerViewControllerDelegate)?) {
        let adapter = delegate.map { delegate -> PickerAdapter in
            let adapter = PickerAdapter()
            adapter.target = delegate
            return adapter
        }
        objc_setAssociatedObject(self, adapterKey, adapter, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        nativeDelegate = adapter
    }
}
