import UIKit
import SwiftUI
import DeveloperToolsSupport

extension Color {
  @_silgen_name("$s7SwiftUI5ColorVyAC21DeveloperToolsSupport0C8ResourceVcfC")
  public init(encoreResource resource: DeveloperToolsSupport.ColorResource) {
    self.init(resource.name, bundle: resource.bundle)
  }
}

@_silgen_name("encore_symbol")
private func symbolBytes(_ name: UnsafePointer<CChar>, _ length: UnsafeMutablePointer<Int>) -> UnsafeRawPointer?

private let images: NSCache<NSString, UIImage> = {
    let cache = NSCache<NSString, UIImage>()
    cache.countLimit = 128
    return cache
}()

#if ENCORE_MOBILE
// Restrict fallback to monochrome symbol assets whose base names
// describe a known system symbol. Photos and ordinary images stay native.
private func systemGlyph(_ path: String, configuration: UIImage.SymbolConfiguration) -> UIImage? {
    guard let leaf = path.split(separator: "/").last else { return nil }
    let sizes: Set<Substring> = ["xs", "sm", "md", "lg", "xl", "regular", "button"]
    let pieces = leaf.lowercased().split { $0 == "-" || $0 == "_" || $0 == "." }
    let key = pieces.filter { !sizes.contains($0) }.joined(separator: ".")
    let names = ["microphone": "mic", "microphone.fill": "mic.fill",
                 "ellipsis.horizontal": "ellipsis", "more.horizontal": "ellipsis",
                 "copy": "doc.on.doc", "trash.can": "trash", "share": "square.and.arrow.up",
                 "arrow.up.open.base": "square.and.arrow.up",
                 "volume.high": "speaker.wave.3", "speaker.sound.wave.1": "speaker.wave.1",
                 "speaker.sound.wave.2": "speaker.wave.2", "speaker.sound.wave.3": "speaker.wave.3",
                 "thumbs.up": "hand.thumbsup", "thumbs.down": "hand.thumbsdown",
                 "refresh": "arrow.clockwise", "arrows.clockwise.rotate": "arrow.2.circlepath"]
    return UIImage(systemName: names[key] ?? key, withConfiguration: configuration)
}
#endif

func localSymbol(_ resource: DeveloperToolsSupport.ImageResource) -> UIImage? {
    let name = resource.name
    #if ENCORE_MOBILE
    // A custom symbol may be present in its bundle but have no backing
    // CGImage on iOS 16. Render a template from the client resource itself.
    let key = (resource.bundle.bundlePath + "/" + name) as NSString
    if let image = images.object(forKey: key) { return image }
    guard let image = UIImage(named: name, in: resource.bundle, compatibleWith: nil),
          image.isSymbolImage, image.renderingMode != .alwaysOriginal else { return nil }
    let configuration = UIImage.SymbolConfiguration(pointSize: 18, weight: .regular)
    // The app's own glyph (SymbolTransforms.m makes newer ones draw on iOS 16); a system look-alike only without it.
    let glyph = image.applyingSymbolConfiguration(configuration)
        ?? systemGlyph(name, configuration: configuration) ?? image
    let source = glyph.withTintColor(.black, renderingMode: .alwaysOriginal)
    let size = source.size
    guard size.width > 0, size.height > 0, size.width <= 128, size.height <= 128 else { return nil }
    let bitmap = UIGraphicsImageRenderer(size: size).image { _ in
        source.draw(in: CGRect(origin: .zero, size: size))
    }.withRenderingMode(.alwaysTemplate)
    images.setObject(bitmap, forKey: key)
    return bitmap
    #else
    guard name.hasPrefix("OpenAI/Symbols/") else { return nil }
    if let image = images.object(forKey: name as NSString) { return image }
    var length = 0
    guard let address = name.withCString({ symbolBytes($0, &length) }), length > 0 else { return nil }
    let data = Data(bytesNoCopy: UnsafeMutableRawPointer(mutating: address), count: length, deallocator: .none)
    guard let image = UIImage(data: data, scale: 4)?.withRenderingMode(.alwaysTemplate) else { return nil }
    images.setObject(image, forKey: name as NSString)
    return image
    #endif
}

private var seenNames = Set<String>()
func diagnoseAsset(_ resource: DeveloperToolsSupport.ImageResource, _ source: String) {
    #if TRACE_ASSETS
    if Thread.isMainThread, seenNames.count < 150, seenNames.insert(source + resource.name).inserted {
        let image = UIImage(named: resource.name, in: resource.bundle, compatibleWith: nil)
        let status = image.map { "\($0.size) cg=\($0.cgImage != nil) symbol=\($0.isSymbolImage)" } ?? "missing"
        fputs("ASSET \(source) \(resource.bundle.bundleURL.lastPathComponent) \(resource.name) \(status)\n", stderr)
    }
    #endif
}

extension Image {
  @_silgen_name("$s7SwiftUI5ImageVyAC21DeveloperToolsSupport0C8ResourceVcfC")
  public init(encoreResource resource: DeveloperToolsSupport.ImageResource) {
    if let image = localSymbol(resource) {
        self.init(uiImage: image)
        return
    }
    diagnoseAsset(resource, "swiftui")
    self.init(resource.name, bundle: resource.bundle)
  }
}
