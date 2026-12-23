// Host cluster C symbols. _UIUpdateAdaptiveRateNeeded (Mach-O __UIUpdateAdaptiveRateNeeded) is a swift_once-cached feature flag in UIKit 27 (variable frame
// rate for SwiftUI render loops); iOS 16 UIKit has no adaptive-rate machinery, so report "not needed".
#include <stdbool.h>
bool _UIUpdateAdaptiveRateNeeded(void) { return false; }
