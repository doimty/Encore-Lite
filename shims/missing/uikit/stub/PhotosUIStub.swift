// Type-checking stand-in for the compatibility library's PhotosUI types (module EncorePhotosUI, prebuilt
// base/photosui objects, of which there is no source). Never linked. The types are resilient, so only the names
// matter: properties are read through their exported accessors and enum cases through their exported tags.
import Foundation

public struct PHPickerFilter {
    public var _kind: UInt8 { fatalError() }
    public var _children: [PHPickerFilter] { fatalError() }
    public init(_ kind: UInt8) { fatalError() }
}
public struct PHPickerConfiguration {
    public enum AssetRepresentationMode { case automatic, current, compatible }
    public enum Selection { case `default`, ordered, continuous, continuousAndOrdered }
    public var filter: PHPickerFilter? { fatalError() }
    public var selectionLimit: Int { fatalError() }
    public var preferredAssetRepresentationMode: AssetRepresentationMode { fatalError() }
    public var selection: Selection { fatalError() }
    public var preselectedAssetIdentifiers: [String] { fatalError() }
}
public struct PHPickerResult {
    public init(itemProvider: NSItemProvider, assetIdentifier: String?) { fatalError() }
}
public protocol PHPickerViewControllerDelegate: AnyObject {
    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult])
}
