// Module SFSymbols: the four symbol tables SFSymbols 27 exports and SwiftUICore/Symbols read
// (symbol_order, nofill_to_fill and their private variants). Generated from the iOS 27 SFSymbols
// __AUTH_CONST data (static array of 8647 / 1751 names, 2931 / 405 name pairs); do not edit by hand.
import Foundation

private func lines(_ text: String) -> [String] {
    text.split(separator: "\n", omittingEmptySubsequences: true).map(String.init)
}

private func pairs(_ text: String) -> [String: String] {
    var result: [String: String] = [:]
    result.reserveCapacity(4096)
    for line in text.split(separator: "\n", omittingEmptySubsequences: true) {
        guard let tab = line.firstIndex(of: "\t") else { continue }
        let key = String(line[line.startIndex..<tab])
        if result[key] == nil { result[key] = String(line[line.index(after: tab)...]) }
    }
    return result
}

public let symbol_order: [String] = lines(symbolOrderText)
public let private_symbol_order: [String] = lines(privateSymbolOrderText)
public let nofill_to_fill: [String: String] = pairs(nofillToFillText)
public let private_nofill_to_fill: [String: String] = pairs(privateNofillToFillText)
