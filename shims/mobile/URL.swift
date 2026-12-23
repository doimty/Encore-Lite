import Foundation

// Let iOS 16 parse the URL. When escaping is requested, preserve existing
// percent escapes and delimiters and encode spaces and non-ASCII characters
// in the path, query and fragment. Never rewrite an authority or scheme.
private func legacyURLString(_ string: String, encode: Bool) -> String? {
    guard !string.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains) else { return nil }
    var start = string.startIndex
    if let scheme = string.range(of: "://") {
        start = scheme.upperBound
    } else if string.hasPrefix("//") {
        start = string.index(start, offsetBy: 2)
    }
    if start != string.startIndex {
        start = string[start...].firstIndex(where: { "/?#".contains($0) }) ?? string.endIndex
    }
    let suffix = string[start...]
    let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~:/?#[]@!$&'()*+,;=%")
    guard let result = String(suffix).addingPercentEncoding(withAllowedCharacters: allowed) else { return nil }
    guard encode || suffix == result else { return nil }
    return String(string[..<start]) + result
}

extension URLComponents {
    @_silgen_name("$s10Foundation13URLComponentsV6string25encodingInvalidCharactersACSgSSh_SbtcfC")
    public init?(encoreString text: __shared String, encodingInvalidCharacters: Bool) {
        guard let input = legacyURLString(text, encode: encodingInvalidCharacters) else { return nil }
        self.init(string: input)
    }
}

extension URL {
    @_silgen_name("$s10Foundation3URLV6string25encodingInvalidCharactersACSgSSh_SbtcfC")
    public init?(encoreString text: __shared String, encodingInvalidCharacters: Bool) {
        guard let input = legacyURLString(text, encode: encodingInvalidCharacters) else { return nil }
        self.init(string: input)
    }
}
