// Foundation seam: AttributedString.Runs.subscript(nsAttributedStringKeys:) (SPI of iOS 26 Foundation, used by SwiftUI).
//
// Apple's NSAttributesSlice pairs a copy of the runs with the attribute names to keep (the getter converts the
// NSAttributedString.Key array to Strings and stores both).  It is a Sequence over the runs; elements are the ordinary runs, and
// the key list tells consumers which attributes are of interest.  The SPI declaration is not public, so only the layout
// (runs, then keys) and the sequence behaviour are reproduced.
import Foundation

extension AttributedString.Runs {
    public struct NSAttributesSlice: Sequence {
        var runs: AttributedString.Runs
        var keys: [String]

        public func makeIterator() -> AttributedString.Runs.Iterator { runs.makeIterator() }
    }

    public subscript(nsAttributedStringKeys keys: [NSAttributedString.Key]) -> AttributedString.Runs.EncoreFoundationSeam::NSAttributesSlice {
        NSAttributesSlice(runs: self, keys: keys.map(\.rawValue))
    }
}
