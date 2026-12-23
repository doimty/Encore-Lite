import AppIntents
import Foundation
import UniformTypeIdentifiers

extension IntentFile {
    public var encoreAvailableContentTypes: [UTType] {
        @_silgen_name("$s10AppIntents10IntentFileV21availableContentTypesSay22UniformTypeIdentifiers6UTTypeVGvg")
        get {
            if let type { return [type] }
            let ext = URL(fileURLWithPath: filename).pathExtension
            return [UTType(filenameExtension: ext) ?? .data]
        }
    }

    // iOS 16 has a single representation. Don't relabel a file as a
    // different type or leave copies in the caller's temporary directory.
    @_silgen_name("$s10AppIntents10IntentFileV04withD011contentType16allowOpenInPlace11fileHandlerx07UniformG11Identifiers6UTTypeV_Sbx10Foundation3URLV_SbtYaKctYaKlF")
    public func encoreWithFile<Result>(
        contentType: UTType, allowOpenInPlace: Bool,
        fileHandler: @escaping (URL, Bool) async throws -> Result
    ) async throws -> Result {
        guard encoreAvailableContentTypes.contains(where: { $0.conforms(to: contentType) }) else {
            throw CocoaError(.fileReadUnknown)
        }
        if allowOpenInPlace, let url = fileURL, url.isFileURL {
            return try await fileHandler(url, true)
        }
        try Task.checkCancellation()
        let manager = FileManager.default
        let directory = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try manager.createDirectory(at: directory, withIntermediateDirectories: false,
                                    attributes: [.posixPermissions: 0o700])
        defer { try? manager.removeItem(at: directory) }
        let leaf = (filename as NSString).lastPathComponent
        guard !leaf.isEmpty && leaf != ".." && leaf != "." && leaf != "/" && !leaf.utf8.contains(0) else {
            throw CocoaError(.fileWriteInvalidFileName)
        }
        let temp = directory.appendingPathComponent(leaf, isDirectory: false)
        try data.write(to: temp, options: [.withoutOverwriting])
        try Task.checkCancellation()
        return try await fileHandler(temp, false)
    }
}
