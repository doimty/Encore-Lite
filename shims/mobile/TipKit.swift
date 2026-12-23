// TipKit (iOS 17) configuration surface.
//
// iOS 16 has no TipKit, so the framework is loaded weakly. Apps configure it once
// at launch (`try? Tips.configure([.displayFrequency(.immediate)])`). Without the
// framework there is nothing to show tips, so configuring succeeds and does
// nothing. Types keep Apple's names through shims/mobile/aliases.txt.
import Foundation

public enum EncoreTips {
    public struct ConfigurationOption: Sendable {
        public struct DisplayFrequency: Sendable, Equatable {
            let seconds: Double
            public static var immediate: DisplayFrequency { DisplayFrequency(seconds: 0) }
            public static var hourly: DisplayFrequency { DisplayFrequency(seconds: 3600) }
            public static var daily: DisplayFrequency { DisplayFrequency(seconds: 86_400) }
            public static var weekly: DisplayFrequency { DisplayFrequency(seconds: 604_800) }
            public static var monthly: DisplayFrequency { DisplayFrequency(seconds: 2_592_000) }
        }
        let frequency: DisplayFrequency?

        @_silgen_name("$s6TipKit4TipsO19ConfigurationOptionV16displayFrequencyyA2E07DisplayG0VFZ")
        public static func _encoreDisplayFrequency(_ frequency: DisplayFrequency) -> ConfigurationOption {
            ConfigurationOption(frequency: frequency)
        }
    }

    @_silgen_name("$s6TipKit4TipsO9configureyySayAC19ConfigurationOptionVGKFZ")
    public static func _encoreConfigure(_ options: [ConfigurationOption]) throws {}
}

extension EncoreTips.ConfigurationOption.DisplayFrequency {
    @_silgen_name("$s6TipKit4TipsO19ConfigurationOptionV16DisplayFrequencyV9immediateAGvgZ")
    public static func _encoreImmediate() -> Self { .immediate }
}
