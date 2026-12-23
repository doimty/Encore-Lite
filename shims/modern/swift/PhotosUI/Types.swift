// PhotosUI Swift types iOS 17-27 added that the ported _PhotosUI_SwiftUI stores in its own types: their metadata is
// requested while those types are laid out, so it must exist even where the behaviour does not. Built with ABI name
// PhotosUI (scripts/build_modern_compat.py); iOS 16's picker ignores the values.
public struct PHPickerMode: Equatable, Hashable, Sendable {
    let value: Int
    public static let `default` = PHPickerMode(value: 0)
    public static var compact: PHPickerMode { PHPickerMode(value: 1) }
}

public struct _PHPickerCollectionConfiguration: Equatable, Hashable, Sendable {
    public init() {}
}

public enum PVSInterfaceType: Hashable, Sendable { case unspecified }
public enum PVSProvenanceImageSource: Hashable, Sendable { case unspecified }
public struct PVSAngelSharedAlbumCreationConfiguration: Sendable {}
public struct PVSClientSharedAlbumPostingConfiguration: Sendable {}
public struct PVSAngelSharedAlbumCustomizationConfiguration: Sendable {}
public struct PVSUtilities: Sendable {
    public enum SandboxExtensionPolicy: Hashable, Sendable { case unspecified }
}
