import Foundation

// Go through iOS 16's Collection witnesses. The specialized CharacterView
// accessors are newer, even though the public Collection API already exists.
@inline(never)
private func textFromCharacters<C: Collection>(_ view: C) -> String where C.Element == Character {
    var result = ""
    for character in view { result.append(character) }
    return result
}

extension String {
    @_silgen_name("$sSS10FoundationE11_charactersSSAA16AttributedStringV13CharacterViewV_tcfC")
    public init(encoreCharacters view: AttributedString.CharacterView) {
        self = textFromCharacters(view)
    }
}

extension AttributedString.CharacterView {
    @_silgen_name("$s10Foundation16AttributedStringV13CharacterViewV6_countSivg")
    public func encoreCount() -> Int { count }

    @_silgen_name("$s10Foundation16AttributedStringV13CharacterViewV6_index_8offsetBy07limitedH0AC5IndexVSgAJ_SiAJtF")
    public func encoreIndex(_ index: Index, offsetBy n: Int, limitedBy limit: Index) -> Index? {
        self.index(index, offsetBy: n, limitedBy: limit)
    }

    @_silgen_name("$s10Foundation16AttributedStringV13CharacterViewV6_index_8offsetByAC5IndexVAI_SitF")
    public func encoreIndex(_ index: Index, offsetBy n: Int) -> Index {
        self.index(index, offsetBy: n)
    }

    @_silgen_name("$s10Foundation16AttributedStringV13CharacterViewV9_distance4from2toSiAC5IndexV_AJtF")
    public func encoreDistance(from: Index, to: Index) -> Int { distance(from: from, to: to) }
}

import SwiftUI

extension Text {
    @_silgen_name("$s7SwiftUI4TextV15foregroundStyleyACxAA05ShapeE0RzlF")
    public func encoreForeground<Style: ShapeStyle>(_ style: Style) -> Text {
        if let color = style as? Color { return foregroundColor(color) }
        return self
    }
}
