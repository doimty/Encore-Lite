import AppIntents
import SwiftUI

extension Button {
    // iOS 16 renders widgets as snapshots. Build the label normally and
    // leave taps to the host's widget URL. Never run an intent on render.
    public init<I: AppIntent>(intent: I, @ViewBuilder label: () -> Label) {
        self.init(action: {}, label: label)
    }
}
