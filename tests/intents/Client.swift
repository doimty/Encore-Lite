// Use the public SDK declarations only. No intent is registered.
import Darwin
import AppIntents
import Foundation
import UniformTypeIdentifiers

private enum TestFailure: Error { case handler(URL), wrongType, check(Int) }

@main struct Client {
    static func main() async {
        do {
            try await run()
        } catch {
            print("App Intents failed", error)
            exit(1)
        }
    }

    static func check(_ ok: Bool, line: Int = #line) throws {
        if !ok { throw TestFailure.check(line) }
    }

    static func run() async throws {
        let bytes = Data("shared SDK".utf8)
        let file = IntentFile(data: bytes, filename: "sample.txt", type: .plainText)
        try check(file.availableContentTypes == [.plainText])
        let manager = FileManager.default
        let saved = try await file.withFile(contentType: .text) { url, inPlace in
            try check(!inPlace && url.lastPathComponent == "sample.txt")
            let copy = try Data(contentsOf: url)
            try check(copy == bytes)
            return url
        }
        try check(!manager.fileExists(atPath: saved.deletingLastPathComponent().path))
        do {
            try await file.withFile(contentType: .plainText) { url, inPlace in
                try check(!inPlace && manager.fileExists(atPath: url.path))
                throw TestFailure.handler(url)
            }
            throw TestFailure.check(#line)
        } catch TestFailure.handler(let url) {
            try check(!manager.fileExists(atPath: url.deletingLastPathComponent().path))
        }
        do {
            try await file.withFile(contentType: .png) { _, _ in throw TestFailure.wrongType }
            throw TestFailure.check(#line)
        } catch let error as CocoaError {
            try check(error.code == .fileReadUnknown)
        }
        let original = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".txt")
        try bytes.write(to: original, options: .withoutOverwriting)
        defer { try? manager.removeItem(at: original) }
        let disk = IntentFile(fileURL: original, type: .plainText)
        let location = try await disk.withFile(contentType: .data, allowOpenInPlace: true) { url, inPlace in
            try check(inPlace)
            return url
        }
        try check(location == original && manager.fileExists(atPath: location.path))
        let display = DisplayRepresentation(title: "Item", subtitle: "Subtitle", synonyms: ["Object"])
        try check(String(localized: display.title) == "Item")
        try check(display.subtitle.map { String(localized: $0) } == "Subtitle")
        let parameter = IntentParameter<IntentFile?>(title: "File", default: file,
                                                    supportedContentTypes: [.plainText])
        try check(parameter.isOptional && parameter.defaultValue?.data == bytes)
        try check(parameter.wrappedValue?.data == bytes)
        parameter.wrappedValue = disk
        try check(parameter.wrappedValue?.fileURL == original)
        parameter.wrappedValue = nil
        // The iOS 16 getter supplies the default after the value is cleared.
        try check(parameter.wrappedValue?.data == bytes)
        let optional = IntentParameter<IntentFile?>(title: "File", supportedContentTypes: [.plainText])
        optional.wrappedValue = disk
        try check(optional.wrappedValue?.fileURL == original)
        optional.wrappedValue = nil
        if case .some = optional.wrappedValue { throw TestFailure.check(#line) }
        print("App Intents passed typed file access, success and failure cleanup, type mismatch, in-place URL, display and file parameter checks")
    }
}
