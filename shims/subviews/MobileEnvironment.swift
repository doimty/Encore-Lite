#if ENCORE_MOBILE
import SwiftUI
import UIKit

private enum ActiveOverride: EnvironmentKey { static var defaultValue: Bool? { nil } }
private enum CaptureOverride: EnvironmentKey { static var defaultValue: Bool? { nil } }
private enum LabelsOverride: EnvironmentKey { static var defaultValue: Visibility { .automatic } }
private enum BadgeOverride: EnvironmentKey { static var defaultValue: BadgeProminence { .standard } }

public struct BadgeProminence: Sendable, Equatable {
    private let amount: Int
    public static var standard: Self { Self(amount: 0) }
    public static var increased: Self { Self(amount: 1) }
    public static var decreased: Self { Self(amount: -1) }
}

// iOS 17's window-dismissal action. iPhone has a single window, so closing "another"
// window has nothing to act on.
public struct DismissWindowAction: Sendable {
    public func callAsFunction(id: String) {}
    public func callAsFunction<D: Codable & Hashable>(id: String, value: D) {}
    public func callAsFunction<D: Codable & Hashable>(value: D) {}
}

// Swift's key-path walker also needs the property descriptors. The mobile
// alias list exports those from these very same computed properties.
extension EnvironmentValues {
    public var encoreAppearsActive: Bool {
        @_silgen_name("$s7SwiftUI17EnvironmentValuesV13appearsActiveSbvg")
        get { self[ActiveOverride.self] ?? (scenePhase == .active) }
        @_silgen_name("$s7SwiftUI17EnvironmentValuesV13appearsActiveSbvs")
        set { self[ActiveOverride.self] = newValue }
    }
    public var encoreSceneCaptured: Bool {
        @_silgen_name("$s7SwiftUI17EnvironmentValuesV15isSceneCapturedSbvg")
        get { self[CaptureOverride.self] ?? encoreScreenCaptureStatus() }
        @_silgen_name("$s7SwiftUI17EnvironmentValuesV15isSceneCapturedSbvs")
        set { self[CaptureOverride.self] = newValue }
    }
    public var encoreLabelsVisibility: Visibility {
        @_silgen_name("$s7SwiftUI17EnvironmentValuesV16labelsVisibilityAA0F0Ovg")
        get { self[LabelsOverride.self] }
        @_silgen_name("$s7SwiftUI17EnvironmentValuesV16labelsVisibilityAA0F0Ovs")
        set { self[LabelsOverride.self] = newValue }
    }
    public var encoreDismissWindow: DismissWindowAction {
        @_silgen_name("$s7SwiftUI17EnvironmentValuesV13dismissWindowAA07DismissF6ActionVvg")
        get { DismissWindowAction() }
    }
    public var encoreBadgeProminence: BadgeProminence {
        @_silgen_name("$s7SwiftUI17EnvironmentValuesV15badgeProminenceAA05BadgeF0Vvg")
        get { self[BadgeOverride.self] }
        @_silgen_name("$s7SwiftUI17EnvironmentValuesV15badgeProminenceAA05BadgeF0Vvs")
        set { self[BadgeOverride.self] = newValue }
    }
}
@_silgen_name("encoreScreenCaptureStatus") private func encoreScreenCaptureStatus() -> Bool
#endif
