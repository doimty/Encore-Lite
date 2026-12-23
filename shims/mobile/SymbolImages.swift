// `Image(systemName:)` for names iOS 16's SwiftUI does not list: it gives up before asking the catalog, so the
// catalog fallback in SymbolNames.m is never reached. rewrite_app.py renames these two imports to the wrappers.
import SwiftUI
import UIKit

@_silgen_name("encore_older_symbol_name") private func encoreOlderSymbolName(_ name: UnsafePointer<CChar>) -> UnsafePointer<CChar>?

private func encoreSymbolName(_ name: String) -> String {
    let renamed = name.withCString { encoreOlderSymbolName($0).map { String(cString: $0) } } ?? name
    if UIImage(systemName: renamed) != nil { return renamed }
    // Newer than this system altogether (questionmark.shield): draw the nearest relative rather than nothing, by
    // dropping trailing parts of the name until a symbol exists.
    var parts = renamed.split(separator: ".")
    while parts.count > 1 {
        parts.removeLast()
        let shorter = parts.joined(separator: ".")
        if UIImage(systemName: shorter) != nil { return shorter }
    }
    return renamed
}

extension Image {
    @_silgen_name("$encoreImageSystemName")
    public init(encoreSystemName name: String) {
        self.init(systemName: encoreSymbolName(name))
    }

    @_silgen_name("$encoreImageSystemVariable")
    public init(encoreSystemName name: String, variableValue: Double?) {
        self.init(systemName: encoreSymbolName(name), variableValue: variableValue)
    }
}
